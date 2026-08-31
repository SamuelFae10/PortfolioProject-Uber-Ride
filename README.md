# Uber Ride Analytics 

Analysis of ~150,000 Uber rides throughout 2025, built across three layers: SQL for data cleaning and querying, Python for pattern exploration and visualization, and Power BI to consolidate everything into an executive dashboard.  
The core question behind this project was not just "what do the numbers look like," but where the operation is losing revenue and why.



## Database (uber.xlsx)

The uber ride database containing around 150,000 rows, with all the information required for the project.
To run the Python notebook commands and reproduce the analysis locally, you need to download the dataset file `uber.xlsx` and place it in the project root folder.

## Dashboard (Power BI)

![alt text](uber_dashboard.png)


## Key Insights from the Data

1. **Nearly 4 out of 10 rides never happen.**  
   Out of 150,000 requests, only 91,950 (61%) were completed. The remaining 39% are split between driver cancellations, customer cancellations, lack of available drivers, and incomplete rides — indicating that demand exists, but the operation fails to convert a significant portion of it.

2. **Drivers cancel 2.5 times more than customers.**  
   Driver-initiated cancellations account for the largest portion of lost rides, with top reasons tied to passenger- and vehicle-related issues. Customer cancellations stem from operational friction: incorrect pickup address, driver not moving toward pickup, or change of plans. These represent two distinct problems requiring distinct solutions.

3. **Cancellation rate is practically uniform across all vehicle types (~25%).**  
   This is a key finding by elimination: the issue is not tied to a specific vehicle category (e.g., "Bike cancels more"), but is structural across the entire operation — likely related to driver supply or matching algorithms.

4. **February breaks the annual trend.**  
   Completed ride volume drops sharply in February and only recovers in March — making it the sole anomaly in an otherwise stable monthly pattern throughout the year. Further investigation is needed to determine whether this was driven by seasonality, a single event, or a period-specific operational bottleneck.

5. **Peak hours are clearly defined: 5 PM – 7 PM.**  
   Late afternoon concentrates the highest daily ride volume, typical of post-work commute hours — providing a direct indicator for fleet sizing and hourly incentives.

6. **Auto leads in volume and revenue, but average ticket grows with distance.**  
   Short rides dominate in volume, but long-distance rides (40km+), despite being a minority, yield a significantly higher average ticket — suggesting an opportunity to segment pricing strategy by distance profile rather than just vehicle type.

7. **Driver ratings (4.23) are systematically lower than customer ratings (4.40), a gap consistent across all vehicle categories.**  
   This is not a vehicle category issue, but an operational standard: drivers face stricter evaluations (or encounter more friction) than customers.



## SQL (`uber_analysis.sql`) — PostgreSQL

Where raw data is processed and detailed queries reside:

- **Staging & Cleaning:** Deduplication, text normalization, null handling, and derived columns (year, month, distance buckets), backed by database indexes for query optimization.
- **Dashboard KPIs:** Completed/lost rides, monthly revenue, revenue by vehicle type, top pickup/dropoff locations, average ratings.
- **Insight-Driven Queries:** Driver vs. customer cancellation reason breakdown, cancellation rate by vehicle, hourly and day-of-week volume distribution, payment method analysis, and top frequent riders.



## Python (`uber_analysis.ipynb`) — pandas, numpy, matplotlib

A linear exploratory notebook designed to explore the dataset and render 7 supporting charts directly within GitHub:

1. Completed rides by month (highlighting the February drop)
2. Total revenue by vehicle type
3. Average driver rating by vehicle type
4. Distribution of ride statuses
5. Ride volume by vehicle type
6. Average ticket by distance range (binned via `numpy`)
7. Monthly revenue vs. lost rides (dual-axis plot)

Also exports a vehicle summary table to `vehicle_summary.csv`.

### Running Locally

Make sure you have downloaded `uber.xlsx` to the project directory before running:

```bash
pip install pandas numpy matplotlib openpyxl jupyter
jupyter notebook uber_analysis.ipynb