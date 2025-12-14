drop table transactions_info;

CREATE database customer_transactions;

UPDATE customers SET Gender = NULL WHERE Gender ='';

UPDATE customers SET Age = NULL WHERE Age ='';

ALTER TABLE customers MODIFY AGE INT NULL;

SELECT * FROM transactions;

CREATE TABLE transactions (
    date_new DATE,
    Id_check INT,
    ID_client INT,
    Count_products DECIMAL(10, 3),
    Sum_payment DECIMAL(10, 2));
    
LOAD DATA INFILE "C:\\ProgramData\\MySQL\\MySQL Server 8.0\\Uploads\\transactions_final.csv"
INTO TABLE transactions
FIELDS TERMINATED BY ','
LINES TERMINATED BY '\n'
IGNORE 1 ROWS;

SHOW VARIABLES LIKE 'secure_file_priv';

# 1. Список клиентов с непрерывной историей за год
WITH Monthly_Transactions AS (
	SELECT
        t.ID_client,
        STR_TO_DATE(DATE_FORMAT(t.date_new, '%Y-%m-01'), '%Y-%m-%d') AS transaction_month
    FROM
        transactions t
    WHERE
        t.date_new >= '2015-06-01' AND t.date_new < '2016-06-01'
    GROUP BY
        t.ID_client, transaction_month
),
Continuous_Clients AS (
	SELECT
        ID_client
    FROM
        Monthly_Transactions
    GROUP BY
        ID_client
    HAVING
    COUNT(DISTINCT transaction_month) = 12
)
SELECT
    cc.ID_client,
    COUNT(t.Id_check) AS Total_Operations,
    AVG(t.Sum_payment) AS Avg_Check_Total_Period,
    SUM(t.Sum_payment) / 12 AS Avg_Monthly_Purchase_Amount
FROM
    Continuous_Clients cc
JOIN
    transactions t ON cc.ID_client = t.ID_client
WHERE
    t.date_new >= '2015-06-01' AND t.date_new < '2016-06-01'
GROUP BY
    cc.ID_client
ORDER BY
    cc.ID_client;
# В результате получили список ID_client, Total_Operations, Avg_Check_Total_Period (средний чек за весь год), 
# и Avg_Monthly_Purchase_Amount (общая сумма покупок / 12).

# 2. Информация в разрезе месяцев.
WITH Monthly_Data AS (
	SELECT
        STR_TO_DATE(DATE_FORMAT(date_new, '%Y-%m-01'), '%Y-%m-%d') AS Month_Start_Date,
        COUNT(Id_check) AS Monthly_Operations_Count,
        SUM(Sum_payment) AS Monthly_Sum,
        AVG(Sum_payment) AS Avg_Monthly_Check,
        COUNT(DISTINCT ID_client) AS Distinct_Clients_Count
	FROM
        transactions
    WHERE
        date_new >= '2015-06-01' AND date_new < '2016-06-01'
    GROUP BY
        Month_Start_Date
),
Year_Totals AS (
	SELECT
        SUM(Monthly_Operations_Count) AS Total_Year_Operations,
        SUM(Monthly_Sum) AS Total_Year_Sum
    FROM
        Monthly_Data
)
SELECT
    MD.Month_Start_Date,
    MD.Avg_Monthly_Check,
    MD.Monthly_Operations_Count AS Total_Operations_In_Month,
    MD.Monthly_Operations_Count / MD.Distinct_Clients_Count AS Avg_Monthly_Operations,
    MD.Distinct_Clients_Count AS Avg_Distinct_Clients,
    (MD.Monthly_Operations_Count / YT.Total_Year_Operations) * 100 AS Pct_Of_Year_Operations,
    (MD.Monthly_Sum / YT.Total_Year_Sum) * 100 AS Pct_Of_Year_Sum
FROM
    Monthly_Data MD, Year_Totals YT
ORDER BY
    MD.Month_Start_Date;
    
# Доля затрат по полу (M/F/NA) в каждом месяце
WITH Monthly_Gender_Data AS (
	SELECT
        STR_TO_DATE(DATE_FORMAT(t.date_new, '%Y-%m-01'), '%Y-%m-%d') AS Month_Start_Date,
        COALESCE(c.Gender, 'NA') AS Gender_Group,
        SUM(t.Sum_payment) AS Monthly_Sum_By_Gender,
        COUNT(t.Id_check) AS Monthly_Ops_By_Gender
    FROM
        transactions t
    JOIN
        customers c ON t.ID_client = c.ID_client
    WHERE
        t.date_new >= '2015-06-01' AND t.date_new < '2016-06-01'
    GROUP BY
        Month_Start_Date, Gender_Group
)
SELECT
    Month_Start_Date,
    Gender_Group,
    Monthly_Ops_By_Gender,
    Monthly_Sum_By_Gender,
	SUM(Monthly_Sum_By_Gender) OVER (PARTITION BY Month_Start_Date) AS Total_Month_Sum,
    (Monthly_Sum_By_Gender / SUM(Monthly_Sum_By_Gender) OVER (PARTITION BY Month_Start_Date)) * 100 AS Pct_Of_Month_Sum_By_Gender
FROM
    Monthly_Gender_Data
ORDER BY
    Month_Start_Date, Gender_Group;
    
# 3. Возрастные группы клиентов с шагом 10 лет и отдельно клиентов, у которых нет данной информации, 
# с параметрами сумма и количество операций за весь период, и поквартально - средние показатели и %.

WITH Age_Grouped_Data AS (
		SELECT
        t.Id_check,
        t.Sum_payment,
        CASE
            WHEN c.Age IS NULL THEN 'NA'
            WHEN c.Age < 10 THEN '00-09'
            ELSE CONCAT(FLOOR(c.Age / 10) * 10, '-', FLOOR(c.Age / 10) * 10 + 9)
        END AS Age_Group,
        QUARTER(t.date_new) AS Transaction_Quarter,
        STR_TO_DATE(DATE_FORMAT(t.date_new, '%Y-%m-01'), '%Y-%m-%d') AS Transaction_Month
    FROM
        transactions t
    JOIN
        customers c ON t.ID_client = c.ID_client
    WHERE
        t.date_new >= '2015-06-01' AND t.date_new < '2016-06-01'
),
Total_Data_By_Age AS (
SELECT
        Age_Group,
        SUM(Sum_payment) AS Total_Sum_Period,
        COUNT(Id_check) AS Total_Ops_Period
    FROM
        Age_Grouped_Data
    GROUP BY
        Age_Group
),
Quarterly_Data_By_Age AS (
	SELECT
        Age_Group,
        Transaction_Quarter,
        COUNT(Id_check) AS Quarterly_Ops_Count,
        SUM(Sum_payment) AS Quarterly_Sum,
        AVG(Sum_payment) AS Avg_Quarterly_Check
    FROM
        Age_Grouped_Data
    GROUP BY
        Age_Group, Transaction_Quarter
),
Quarterly_Totals AS (
	SELECT
        Transaction_Quarter,
        SUM(Quarterly_Sum) AS Total_Quarter_Sum
    FROM
        Quarterly_Data_By_Age
    GROUP BY
        Transaction_Quarter
)
SELECT
    TDA.Age_Group,
    TDA.Total_Sum_Period,
    TDA.Total_Ops_Period,
    QDA.Transaction_Quarter,
    QDA.Avg_Quarterly_Check,
    QDA.Quarterly_Ops_Count,
    (QDA.Quarterly_Sum / QT.Total_Quarter_Sum) * 100 AS Pct_Of_Quarterly_Sum
FROM
    Total_Data_By_Age TDA
LEFT JOIN
    Quarterly_Data_By_Age QDA ON TDA.Age_Group = QDA.Age_Group
LEFT JOIN
    Quarterly_Totals QT ON QDA.Transaction_Quarter = QT.Transaction_Quarter
ORDER BY
    TDA.Age_Group, QDA.Transaction_Quarter;




