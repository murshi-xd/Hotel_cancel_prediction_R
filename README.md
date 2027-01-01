# Hotel booking cancellations

An R project that looks at why hotel bookings are cancelled, and predicts which ones will be. It uses 119,390 bookings from a city hotel and a resort hotel, with arrivals between July 2015 and August 2017.

**Result:** of the 20% of bookings the model rates most risky, 66% were cancelled, compared with 35% of all bookings tested.

## What the data shows

![Bar chart of cancellation rate by lead time, rising from 8.4% for bookings made up to a week ahead to 39.7% for over 180 days](images/cancellations_by_lead_time.png)

- **Booking early:** 40% of bookings made over 180 days ahead are cancelled, compared with 8% of those made in the last week.
- **Booking channel:** 35% of online travel agent bookings are cancelled, compared with 15% of direct bookings.
- **Special requests:** 33% of bookings with no requests are cancelled, compared with 21% of those with two.
- **Hotel type:** the city hotel loses 30% of its bookings, and the resort hotel 24%.

## Model results

The models learn from arrivals up to 2 May 2017 and are tested on the 17,387 bookings after that, as a hotel would use them.

| Model | Accuracy | Precision | Recall | F1 | AUC |
|---|---|---|---|---|---|
| Baseline: always "kept" | 0.652 | – | – | – | 0.500 |
| Logistic regression | **0.725** | **0.656** | **0.437** | **0.524** | 0.742 |
| Random forest | 0.716 | 0.642 | 0.415 | 0.504 | 0.724 |
| XGBoost | 0.716 | 0.641 | 0.420 | 0.507 | **0.751** |

The models are close. Logistic regression is slightly more accurate, while XGBoost is slightly better at ranking bookings by risk. Both miss over half of cancellations at the standard 50% cut-off, so they are better for deciding who to contact first than for predicting each booking.

## A mistake I fixed

My original coursework reported over 99% accuracy. That was target leakage: the data includes `reservation_status`, which says whether the booking was cancelled. The model had been given the answer.

This version only uses what is known when a booking is made. It also leaves out parking spaces, which are only recorded for guests who arrive, and removes repeated rows that could appear in both the training and test data.

## Run it

You need R 4.1 or later. Install the packages:

```r
install.packages(c("dplyr", "ggplot2", "pROC", "randomForest", "xgboost"))
```

The script was tested with xgboost 1.7.7. Then run the analysis from the project folder:

```bash
Rscript analysis.R
```

| File | What it does |
|---|---|
| `analysis.R` | Cleans the data, explores it, and trains and compares the models. Takes about a minute. |
| `eda_reports.R` | Creates automatic reports with DataExplorer, SmartEDA and explore, to compare the three packages. Uses a sample of 2,000 bookings and takes a few minutes. |
| `data/hotel_bookings.csv` | The booking data |

## Limitations

- Two hotels over two years may not represent other hotels.
- Special requests and room price may have changed after booking, and the data only has their final values.
- 32,000 repeated rows were removed. Some may have been real group bookings.

## Data and licence

The data comes from *Hotel booking demand datasets* by Antonio, de Almeida and Nunes, published in [Data in Brief (2019)](https://doi.org/10.1016/j.dib.2018.11.126). This project uses a cleaned version from Kaggle. The code is available under the [MIT licence](LICENSE).
