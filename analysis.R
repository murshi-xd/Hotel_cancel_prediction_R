# Predicts which hotel bookings will be cancelled.
# Run from the project folder: Rscript analysis.R

# install.packages(c("dplyr", "ggplot2", "pROC", "randomForest", "xgboost"))
suppressPackageStartupMessages({
  library(dplyr)
  library(ggplot2)
  library(pROC)
  library(randomForest)
  library(xgboost)
})
set.seed(42)
theme_set(theme_minimal(base_size = 13))

# Load and clean ---------------------------------------------------------------

raw <- read.csv("data/hotel_bookings.csv")

bookings <- raw |>
  # Copies of the same row could end up in both the training and test data
  distinct() |>
  # Remove bookings with no guests, and impossible room prices
  filter(adults + coalesce(children, 0) + babies > 0, adr >= 0, adr < 5000) |>
  mutate(
    children = coalesce(children, 0),
    arrival_date = as.Date(paste(arrival_date_year, arrival_date_month, arrival_date_day_of_month),
                           format = "%Y %B %d"),
    arrival_date_month = factor(arrival_date_month, levels = month.name),
    status = factor(is_canceled, levels = c(0, 1), labels = c("Kept", "Cancelled"))
  )

cat(sprintf("%d of %d rows kept, %.1f%% cancelled\n\n",
            nrow(bookings), nrow(raw), 100 * mean(bookings$is_canceled)))

# Explore ----------------------------------------------------------------------

cancel_rate <- function(data, group) {
  data |>
    group_by({{ group }}) |>
    summarise(bookings = n(), cancelled = round(100 * mean(is_canceled), 1)) |>
    as.data.frame()
}

print(cancel_rate(bookings, hotel))
print(cancel_rate(bookings, deposit_type))
print(cancel_rate(bookings, market_segment))
print(cancel_rate(bookings, total_of_special_requests))

lead_time <- bookings |>
  mutate(lead_time = cut(lead_time, c(-1, 7, 30, 90, 180, Inf),
                         labels = c("Up to 1 week", "8-30 days", "31-90 days", "91-180 days", "Over 180 days"))) |>
  cancel_rate(lead_time)
print(lead_time)

plot <- ggplot(lead_time, aes(lead_time, cancelled)) +
  geom_col(fill = "steelblue") +
  geom_text(aes(label = paste0(cancelled, "%")), vjust = -0.5) +
  labs(title = "Bookings made further ahead are cancelled more often",
       x = "Time between booking and arrival", y = "Bookings cancelled (%)")
ggsave("images/cancellations_by_lead_time.png", plot, width = 8, height = 5, dpi = 120, bg = "white")

# Choose features --------------------------------------------------------------

# Only use what is known when the booking is made. Left out on purpose:
#   reservation_status, reservation_status_date  say whether it was cancelled
#   assigned_room_type, booking_changes          are set or changed after booking
#   required_car_parking_spaces                  is only above 0 for guests who arrived
#   country                                      is often only corrected at check-in
#   agent, company                               are ID numbers with many missing values
features <- c(
  "hotel", "lead_time", "arrival_date_month", "stays_in_weekend_nights", "stays_in_week_nights",
  "adults", "children", "babies", "meal", "market_segment", "distribution_channel",
  "is_repeated_guest", "previous_cancellations", "previous_bookings_not_canceled",
  "reserved_room_type", "deposit_type", "days_in_waiting_list", "customer_type", "adr",
  "total_of_special_requests"
)

# Group rare values, so that every category in the test data also appears in training
group_rare <- function(x) {
  counts <- table(x)
  factor(ifelse(counts[as.character(x)] < 200, "Other", as.character(x)))
}
model_data <- bookings |>
  select(all_of(features), status, arrival_date) |>
  mutate(across(where(is.character), group_rare))

# Train on earlier arrivals and test on the latest 20%, as a hotel would in practice
cutoff <- sort(model_data$arrival_date)[floor(0.8 * nrow(model_data))]
train <- model_data |> filter(arrival_date <= cutoff) |> select(-arrival_date)
test <- model_data |> filter(arrival_date > cutoff) |> select(-arrival_date)
cat(sprintf("\nTraining on %d bookings up to %s, testing on %d after\n\n", nrow(train), cutoff, nrow(test)))

# Train and compare models -----------------------------------------------------

evaluate <- function(model, probability) {
  predicted <- probability >= 0.5
  actual <- test$status == "Cancelled"
  precision <- sum(predicted & actual) / sum(predicted)
  recall <- sum(predicted & actual) / sum(actual)
  data.frame(
    model,
    accuracy = mean(predicted == actual),
    precision,
    recall,
    f1 = 2 * precision * recall / (precision + recall),
    auc = as.numeric(auc(actual, probability, quiet = TRUE))
  )
}

logistic <- glm(status ~ ., data = train, family = binomial)
logistic_result <- evaluate("Logistic regression", predict(logistic, test, type = "response"))

forest <- randomForest(status ~ ., data = train, ntree = 200, sampsize = 20000, importance = FALSE)
forest_result <- evaluate("Random forest", predict(forest, test, type = "prob")[, "Cancelled"])

as_matrix <- function(data) model.matrix(status ~ . - 1, data)
boosted <- xgboost(as_matrix(train), label = as.integer(train$status == "Cancelled"),
                   objective = "binary:logistic", nrounds = 200, max_depth = 6, eta = 0.1, verbose = 0)
boosted_probability <- predict(boosted, as_matrix(test))
boosted_result <- evaluate("XGBoost", boosted_probability)

cat(sprintf("Baseline accuracy, always predicting \"kept\": %.3f\n\n", mean(test$status == "Kept")))
results <- bind_rows(logistic_result, forest_result, boosted_result)
print(results |> mutate(across(where(is.numeric), ~ round(.x, 3))))

cat("\nXGBoost predictions against what happened\n")
print(table(Predicted = ifelse(boosted_probability >= 0.5, "Cancelled", "Kept"), Actual = test$status))

# How useful is the ranking? Contact the bookings most likely to cancel first.
riskiest <- order(boosted_probability, decreasing = TRUE)[seq_len(round(0.2 * nrow(test)))]
cat(sprintf("\nOf the 20%% of bookings rated most risky, %.0f%% were cancelled (%.0f%% overall)\n",
            100 * mean(test$status[riskiest] == "Cancelled"), 100 * mean(test$status == "Cancelled")))

importance <- xgb.importance(model = boosted) |>
  as.data.frame() |>
  slice_max(Gain, n = 10)
print(importance |> transmute(Feature, Gain = round(Gain, 3)))
plot <- ggplot(importance, aes(Gain, reorder(Feature, Gain))) +
  geom_col(fill = "steelblue") +
  labs(title = "What the XGBoost model relies on most", x = "Importance (gain)", y = NULL)
ggsave("images/feature_importance.png", plot, width = 8, height = 5, dpi = 120, bg = "white")
