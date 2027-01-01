# Compares three R packages that create exploratory reports automatically.
# Run from the project folder: Rscript eda_reports.R
# Reports are saved in the reports/ folder.

# install.packages(c("DataExplorer", "explore", "SmartEDA", "dplyr"))
suppressPackageStartupMessages(library(dplyr))

dir.create("reports", showWarnings = FALSE)
output <- normalizePath("reports")

bookings <- read.csv("data/hotel_bookings.csv") |>
  select(-agent, -company) |>  # mostly missing ID numbers
  slice_sample(n = 2000)       # SmartEDA is very slow with larger samples

DataExplorer::create_report(bookings, y = "is_canceled", output_dir = output,
                            output_file = "dataexplorer.html",
                            report_title = "Hotel bookings: DataExplorer")

SmartEDA::ExpReport(bookings, Target = "is_canceled", label = "Hotel bookings: SmartEDA",
                    op_dir = output, op_file = "smarteda.html")

explore::report(bookings, target = is_canceled, output_dir = output, output_file = "explore.html")
