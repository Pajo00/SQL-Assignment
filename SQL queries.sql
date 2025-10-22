-- 1. Count customers who joined in calendar year 2023
SELECT COUNT(*) AS customers_joined_2023
FROM customers
WHERE join_date >= DATE '2023-01-01'
  AND join_date <  DATE '2024-01-01';


-- 2. Total revenue per customer (descending)
WITH customer_revenue AS (
  SELECT
    c.customer_id,
    c.full_name,
    SUM(o.total_amount) AS total_revenue
  FROM customers c
  LEFT JOIN orders o
    ON c.customer_id = o.customer_id
  GROUP BY c.customer_id, c.full_name
)
SELECT
  customer_id,
  full_name,
  COALESCE(total_revenue, 0) AS total_revenue
FROM customer_revenue
ORDER BY total_revenue DESC;

-- 3. Top 5 customers by total revenue with rank (rank 1 = highest spender)
WITH customer_revenue AS (
  SELECT
    c.customer_id,
    c.full_name,
    SUM(o.total_amount) AS total_revenue
  FROM customers c
  LEFT JOIN orders o ON c.customer_id = o.customer_id
  GROUP BY c.customer_id, c.full_name
)
SELECT
  customer_id,
  full_name,
  total_revenue,
  DENSE_RANK() OVER (ORDER BY total_revenue DESC) AS revenue_rank
FROM customer_revenue
ORDER BY total_revenue DESC
LIMIT 5;

-- 4. Monthly revenue for every month in 2023
WITH orders_2023 AS (
  SELECT order_date, total_amount
  FROM orders
  WHERE order_date >= DATE '2023-01-01'
    AND order_date <  DATE '2024-01-01'
)
SELECT
  EXTRACT(YEAR FROM order_date)::INT AS year,
  EXTRACT(MONTH FROM order_date)::INT AS month,
  SUM(total_amount) AS monthly_revenue
FROM orders_2023
GROUP BY 1, 2
ORDER BY 1, 2;

-- 5. Customers with no orders in the last 60 days prior to 2023-12-31.
WITH last_orders AS (
  SELECT
    c.customer_id,
    c.full_name,
    MAX(o.order_date) AS last_order_date
  FROM customers c
  LEFT JOIN orders o ON c.customer_id = o.customer_id
  GROUP BY c.customer_id, c.full_name
),
cutoff AS (
  SELECT DATE '2023-12-31' - INTERVAL '60 days' AS cutoff_date
)
SELECT
  l.customer_id,
  l.full_name,
  l.last_order_date
FROM last_orders l
CROSS JOIN cutoff
WHERE l.last_order_date IS NULL
   OR l.last_order_date < cutoff.cutoff_date
ORDER BY l.last_order_date NULLS FIRST, l.customer_id;

-- 6. Average Order Value (AOV) per customer, excluding customers with no orders
SELECT
  c.customer_id,
  c.full_name,
  AVG(o.total_amount) AS AOV
FROM customers c
INNER JOIN orders o
  ON c.customer_id = o.customer_id
GROUP BY c.customer_id, c.full_name
HAVING COUNT(o.order_id) > 0
ORDER BY AOV DESC;

-- 7. Customers with at least one order, total_revenue and dense rank by spend (1 = top spender)
WITH revenue AS (
  SELECT
    c.customer_id,
    c.full_name,
    SUM(o.total_amount) AS total_revenue
  FROM customers c
  INNER JOIN orders o ON c.customer_id = o.customer_id
  GROUP BY c.customer_id, c.full_name
)
SELECT
  customer_id,
  full_name,
  total_revenue,
  DENSE_RANK() OVER (ORDER BY total_revenue DESC) AS spend_rank
FROM revenue
ORDER BY spend_rank, total_revenue DESC;

-- 8. Customers with more than 1 order along with order_count and first/last order dates
WITH orders AS (
  SELECT
    c.customer_id,
    c.full_name,
    COUNT(o.order_id) AS order_count,
    MIN(o.order_date) AS first_order_date,
    MAX(o.order_date) AS last_order_date
  FROM customers c
  INNER JOIN orders o ON c.customer_id = o.customer_id
  GROUP BY c.customer_id, c.full_name
)
SELECT
  customer_id,
  full_name,
  order_count,
  first_order_date,
  last_order_date
FROM orders
WHERE order_count > 1
ORDER BY order_count DESC, last_order_date DESC;

-- 9. Total loyalty points per customer (include customers with zero)
WITH points_per_customer AS (
  SELECT
    lp.customer_id,
    SUM(lp.points_earned) AS total_points
  FROM loyalty_points lp
  GROUP BY lp.customer_id
)
SELECT
  c.customer_id,
  c.full_name,
  COALESCE(p.total_points, 0) AS total_points
FROM customers c
LEFT JOIN points_per_customer p
  ON c.customer_id = p.customer_id
ORDER BY total_points DESC;

-- 10. Loyalty tiers and counts/total points for each tier
WITH points_per_customer AS (
  SELECT
    c.customer_id,
    COALESCE(SUM(lp.points_earned), 0) AS total_points
  FROM customers c
  LEFT JOIN loyalty_points lp ON c.customer_id = lp.customer_id
  GROUP BY c.customer_id
),
tiered AS (
  SELECT
    customer_id,
    total_points,
    CASE
      WHEN total_points >= 500 THEN 'Gold'
      WHEN total_points >= 100 THEN 'Silver'
      ELSE 'Bronze'
    END AS tier
  FROM points_per_customer
)
SELECT
  tier,
  COUNT(*) AS tier_count,
  SUM(total_points) AS tier_total_points
FROM tiered
GROUP BY tier
ORDER BY
  CASE tier WHEN 'Gold' THEN 1 WHEN 'Silver' THEN 2 WHEN 'Bronze' THEN 3 END;

-- 11. Customers with total spend > 50,000 and total loyalty points < 200
WITH revenue AS (
  SELECT
    c.customer_id,
    c.full_name,
    COALESCE(SUM(o.total_amount), 0) AS total_spend
  FROM customers c
  LEFT JOIN orders o ON c.customer_id = o.customer_id
  GROUP BY c.customer_id, c.full_name
),
points AS (
  SELECT
    c.customer_id,
    COALESCE(SUM(lp.points_earned), 0) AS total_points
  FROM customers c
  LEFT JOIN loyalty_points lp ON c.customer_id = lp.customer_id
  GROUP BY c.customer_id
)
SELECT
  r.customer_id,
  r.full_name,
  r.total_spend,
  p.total_points
FROM revenue r
JOIN points p ON r.customer_id = p.customer_id
WHERE r.total_spend > 50000
  AND p.total_points < 200
ORDER BY r.total_spend DESC;

-- 12. Churn risk 

WITH last_orders AS (
  SELECT
    c.customer_id,
    c.full_name,
    MAX(o.order_date) AS last_order_date
  FROM customers c
  LEFT JOIN orders o ON c.customer_id = o.customer_id
  GROUP BY c.customer_id, c.full_name
),
points AS (
  SELECT
    c.customer_id,
    COALESCE(SUM(lp.points_earned), 0) AS total_points
  FROM customers c
  LEFT JOIN loyalty_points lp ON c.customer_id = lp.customer_id
  GROUP BY c.customer_id
),
combined AS (
  SELECT
    l.customer_id,
    l.full_name,
    l.last_order_date,
    p.total_points
  FROM last_orders l
  JOIN points p ON l.customer_id = p.customer_id
),
cutoff AS (
  SELECT DATE '2023-12-31' - INTERVAL '90 days' AS cutoff_date
)
SELECT
  c.customer_id,
  c.full_name,
  c.last_order_date,
  c.total_points
FROM combined c
CROSS JOIN cutoff
WHERE (c.last_order_date IS NULL OR c.last_order_date < cutoff.cutoff_date)
  AND c.total_points < 100  
ORDER BY c.last_order_date NULLS FIRST, c.total_points ASC;








