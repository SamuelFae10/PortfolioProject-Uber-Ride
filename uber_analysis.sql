/* 
   PROJECT: UBER RIDE ANALYTICS - RIDE DATA ANALYSIS
   DATABASE: PostgreSQL


   1. RAW TABLE CREATION (STAGING)
   Here, data is loaded exactly as received from Excel/CSV,
   without transformation, to preserve the original source.
*/

DROP TABLE IF EXISTS staging_uber_rides;

CREATE TABLE staging_uber_rides (
    ride_date                       DATE,
    ride_time                       TIME,
    booking_id                      VARCHAR(20),
    booking_status                  VARCHAR(50),
    customer_id                     VARCHAR(20),
    vehicle_type                    VARCHAR(30),
    pickup_location                 VARCHAR(100),
    drop_location                   VARCHAR(100),
    cancelled_by_customer           SMALLINT,
    customer_cancel_reason          VARCHAR(150),
    cancelled_by_driver             SMALLINT,
    driver_cancel_reason            VARCHAR(150),
    incomplete_ride                 SMALLINT,
    incomplete_ride_reason          VARCHAR(150),
    booking_value                   NUMERIC(10,2),
    ride_distance                   NUMERIC(6,2),
    driver_rating                   NUMERIC(3,2),
    customer_rating                 NUMERIC(3,2),
    payment_method                  VARCHAR(30)
);

/* Example load via psql (adjust file path of the CSV exported from Excel):

   \COPY staging_uber_rides
   FROM '/path/to/uber_rides.csv'
   WITH (FORMAT csv, HEADER true, DELIMITER ',', ENCODING 'UTF8');

*/


/* 
   2. DATA CLEANING AND STANDARDIZATION
   Here we handle nulls, duplicates, data types, and create derived columns
   useful for analysis (year, month, distance buckets, etc.).
*/

-- 2.1 Checking duplicate Booking IDs (business key)
SELECT booking_id, COUNT(*) AS qtd
FROM staging_uber_rides
GROUP BY booking_id
HAVING COUNT(*) > 1
ORDER BY qtd DESC;

-- 2.2 Removing duplicates, keeping the first record (using ctid as tie-breaker)
DELETE FROM staging_uber_rides s
USING staging_uber_rides s2
WHERE s.booking_id = s2.booking_id
  AND s.ctid > s2.ctid;

-- 2.3 Standardizing text (trim + capitalization) and handling null values
--     expected by business rules (e.g., cancelled rides have no value)
DROP TABLE IF EXISTS fato_corridas;

CREATE TABLE fato_corridas AS
SELECT
    booking_id,
    ride_date,
    ride_time,
    ride_date + ride_time                                   AS ride_datetime,
    EXTRACT(YEAR  FROM ride_date)::INT                       AS ano,
    EXTRACT(MONTH FROM ride_date)::INT                       AS mes,
    TO_CHAR(ride_date, 'TMMonth')                            AS mes_nome,
    TRIM(booking_status)                                     AS booking_status,
    CASE
        WHEN booking_status = 'Completed'              THEN 'Concluida'
        WHEN booking_status = 'Cancelled by Customer'  THEN 'Cancelada (Cliente)'
        WHEN booking_status = 'Cancelled by Driver'    THEN 'Cancelada (Motorista)'
        WHEN booking_status = 'No Driver Found'        THEN 'Sem Motorista'
        WHEN booking_status = 'Incomplete'             THEN 'Incompleta'
        ELSE booking_status
    END                                                      AS status_traduzido,
    customer_id,
    TRIM(vehicle_type)                                       AS vehicle_type,
    TRIM(pickup_location)                                    AS pickup_location,
    TRIM(drop_location)                                      AS drop_location,
    COALESCE(cancelled_by_customer, 0)                       AS cancelled_by_customer,
    customer_cancel_reason,
    COALESCE(cancelled_by_driver, 0)                         AS cancelled_by_driver,
    driver_cancel_reason,
    COALESCE(incomplete_ride, 0)                             AS incomplete_ride,
    incomplete_ride_reason,
    -- Cancelled/incomplete rides have no charged value -> kept as NULL
    -- (we do not use 0 to avoid distorting average ticket values)
    booking_value,
    ride_distance,
    driver_rating,
    customer_rating,
    payment_method,
    -- Distance ranges, useful for ride profile analysis
    CASE
        WHEN ride_distance IS NULL      THEN 'N/A'
        WHEN ride_distance <= 10        THEN 'Curta (ate 10km)'
        WHEN ride_distance <= 25        THEN 'Media (10-25km)'
        WHEN ride_distance <= 40        THEN 'Longa (25-40km)'
        ELSE 'Muito longa (40km+)'
    END                                                      AS faixa_distancia
FROM staging_uber_rides
WHERE booking_id IS NOT NULL;

-- 2.4 Post-cleaning consistency check
SELECT
    COUNT(*)                                   AS total_linhas,
    COUNT(DISTINCT booking_id)                 AS booking_ids_unicos,
    SUM(CASE WHEN booking_value < 0 THEN 1 ELSE 0 END) AS valores_negativos,
    SUM(CASE WHEN ride_distance < 0 THEN 1 ELSE 0 END) AS distancias_negativas
FROM fato_corridas;

-- 2.5 Indexes to speed up analytical queries
CREATE INDEX idx_fato_status        ON fato_corridas (booking_status);
CREATE INDEX idx_fato_vehicle       ON fato_corridas (vehicle_type);
CREATE INDEX idx_fato_data          ON fato_corridas (ride_date);
CREATE INDEX idx_fato_ano_mes       ON fato_corridas (ano, mes);


/* 
   3. ANALYTICAL QUERIES - REPLICATING DASHBOARD CARDS
*/

-- 3.1 General KPIs (top cards: Completed / Lost / Revenue / Distance)
SELECT
    COUNT(*) FILTER (WHERE booking_status = 'Completed')                       AS corridas_completadas,
    COUNT(*) FILTER (WHERE booking_status <> 'Completed')                      AS corridas_perdidas,
    ROUND(SUM(booking_value) FILTER (WHERE booking_status = 'Completed'), 2)   AS receita_total,
    ROUND(SUM(ride_distance) FILTER (WHERE booking_status = 'Completed'), 2)   AS distancia_total_km,
    ROUND(AVG(ride_distance) FILTER (WHERE booking_status = 'Completed'), 2)   AS distancia_media_km
FROM fato_corridas;

-- 3.2 Status distribution (donuts "Completed / Cancelled / Incomplete")
SELECT
    status_traduzido,
    COUNT(*)                                            AS qtd_corridas,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)  AS pct_do_total
FROM fato_corridas
GROUP BY status_traduzido
ORDER BY qtd_corridas DESC;

-- 3.3 Completed rides by month (line chart "Completed Bookings")
SELECT
    ano,
    mes,
    mes_nome,
    COUNT(*) AS corridas_completadas
FROM fato_corridas
WHERE booking_status = 'Completed'
GROUP BY ano, mes, mes_nome
ORDER BY ano, mes;

-- 3.4 Monthly revenue (bar chart "Revenue")
SELECT
    ano,
    mes,
    mes_nome,
    ROUND(SUM(booking_value), 2) AS receita_mensal
FROM fato_corridas
WHERE booking_status = 'Completed'
GROUP BY ano, mes, mes_nome
ORDER BY ano, mes;

-- 3.5 Revenue by vehicle type (horizontal bar chart "Revenue by Ve_Type")
SELECT
    vehicle_type,
    COUNT(*)                       AS qtd_corridas,
    ROUND(SUM(booking_value), 2)   AS receita_total,
    ROUND(AVG(booking_value), 2)   AS ticket_medio
FROM fato_corridas
WHERE booking_status = 'Completed'
GROUP BY vehicle_type
ORDER BY receita_total DESC;

-- 3.6 Top 5 pickup locations ("Top Pickup" card)
SELECT
    pickup_location,
    COUNT(*) AS qtd_embarques
FROM fato_corridas
GROUP BY pickup_location
ORDER BY qtd_embarques DESC
LIMIT 5;

-- 3.7 Top 5 dropoff locations ("Top Drop" card)
SELECT
    drop_location,
    COUNT(*) AS qtd_desembarques
FROM fato_corridas
GROUP BY drop_location
ORDER BY qtd_desembarques DESC
LIMIT 5;

-- 3.8 Average customer and driver rating ("Average Customer/Driver Rating" cards)
SELECT
    ROUND(AVG(customer_rating), 2) AS media_avaliacao_cliente,
    ROUND(AVG(driver_rating), 2)   AS media_avaliacao_motorista
FROM fato_corridas
WHERE booking_status = 'Completed';

-- 3.9 Average driver rating by vehicle type (quality ranking)
SELECT
    vehicle_type,
    ROUND(AVG(driver_rating), 2)   AS media_avaliacao_motorista,
    ROUND(AVG(customer_rating), 2) AS media_avaliacao_cliente,
    COUNT(*)                       AS qtd_corridas
FROM fato_corridas
WHERE booking_status = 'Completed'
GROUP BY vehicle_type
ORDER BY media_avaliacao_motorista DESC;


/* 
   4. EXTRA ANALYTICAL QUERIES (VALUE-ADD FOR PORTFOLIO)
*/

-- 4.1 Cancellation reasons by CUSTOMER (ranking)
SELECT
    customer_cancel_reason,
    COUNT(*) AS qtd
FROM fato_corridas
WHERE cancelled_by_customer = 1
GROUP BY customer_cancel_reason
ORDER BY qtd DESC;

-- 4.2 Cancellation reasons by DRIVER (ranking)
SELECT
    driver_cancel_reason,
    COUNT(*) AS qtd
FROM fato_corridas
WHERE cancelled_by_driver = 1
GROUP BY driver_cancel_reason
ORDER BY qtd DESC;

-- 4.3 Incomplete ride reasons (ranking)
SELECT
    incomplete_ride_reason,
    COUNT(*) AS qtd
FROM fato_corridas
WHERE incomplete_ride = 1
GROUP BY incomplete_ride_reason
ORDER BY qtd DESC;

-- 4.4 Most used payment method (completed rides only)
SELECT
    payment_method,
    COUNT(*)                                            AS qtd_corridas,
    ROUND(SUM(booking_value), 2)                        AS receita_total,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)  AS pct_do_total
FROM fato_corridas
WHERE booking_status = 'Completed'
GROUP BY payment_method
ORDER BY qtd_corridas DESC;

-- 4.5 Day of week with most completed rides (demand pattern)
SELECT
    TO_CHAR(ride_date, 'TMDay')       AS dia_semana,
    EXTRACT(DOW FROM ride_date)::INT  AS dow_num,
    COUNT(*)                          AS qtd_corridas
FROM fato_corridas
WHERE booking_status = 'Completed'
GROUP BY dia_semana, dow_num
ORDER BY dow_num;

-- 4.6 Hour bucket with highest ride volume (hourly heatmap)
SELECT
    EXTRACT(HOUR FROM ride_time)::INT AS hora_do_dia,
    COUNT(*)                          AS qtd_corridas
FROM fato_corridas
WHERE booking_status = 'Completed'
GROUP BY hora_do_dia
ORDER BY hora_do_dia;

-- 4.7 Cancellation rate by vehicle type (service quality)
SELECT
    vehicle_type,
    COUNT(*)                                                            AS total_corridas,
    COUNT(*) FILTER (WHERE booking_status = 'Completed')                AS completadas,
    COUNT(*) FILTER (WHERE booking_status LIKE 'Cancelled%')            AS canceladas,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE booking_status LIKE 'Cancelled%')
        / COUNT(*), 2
    )                                                                   AS pct_cancelamento
FROM fato_corridas
GROUP BY vehicle_type
ORDER BY pct_cancelamento DESC;

-- 4.8 Average ticket and average distance by distance range
SELECT
    faixa_distancia,
    COUNT(*)                     AS qtd_corridas,
    ROUND(AVG(booking_value), 2) AS ticket_medio,
    ROUND(AVG(ride_distance), 2) AS distancia_media
FROM fato_corridas
WHERE booking_status = 'Completed'
GROUP BY faixa_distancia
ORDER BY qtd_corridas DESC;

-- 4.9 Top 10 most frequent customers (useful for loyalty programs)
SELECT
    customer_id,
    COUNT(*)                     AS qtd_corridas,
    ROUND(SUM(booking_value), 2) AS total_gasto
FROM fato_corridas
WHERE booking_status = 'Completed'
GROUP BY customer_id
ORDER BY qtd_corridas DESC
LIMIT 10;

-- 4.10 Monthly trend comparing completed vs lost rides (dual axis)
SELECT
    ano,
    mes,
    mes_nome,
    COUNT(*) FILTER (WHERE booking_status = 'Completed')     AS completadas,
    COUNT(*) FILTER (WHERE booking_status <> 'Completed')    AS perdidas
FROM fato_corridas
GROUP BY ano, mes, mes_nome
ORDER BY ano, mes;

