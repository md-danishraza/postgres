-- tables

-- employees(emp_id, name, dept_id, salary, manager_id, hire_date)
-- departments(dept_id, dept_name, location)
-- orders(order_id, customer_id, order_date, amount, status)
-- customers(customer_id, name, city, signup_date)
-- products(product_id, name, category, price)
-- order_items(order_id, product_id, quantity, unit_price)


-- SECTION 1 — Basics (SELECT, WHERE, NULL, DISTINCT)

-- Q1. Find all employees earning between 50,000 and 80,000, sorted by salary descending.
SELECT name, salary
FROM employees
WHERE salary BETWEEN 50000 AND 80000
ORDER BY salary DESC;


-- Q2. Find employees whose manager_id is NULL (top-level managers).
SELECT * FROM employees WHERE manager_id IS NULL;
-- Concept: = NULL never works; must use IS NULL. NULL is unknown, not empty.


-- Q3. Get distinct cities from customers.
SELECT DISTINCT city FROM customers;


-- Q4. Find employees whose name starts with 'A' and contains 'n'.
SELECT * FROM employees
WHERE name LIKE 'A%n%';


-- Q5. What's the difference between WHERE and HAVING?
-- WHERE filters rows before grouping.
-- HAVING filters groups after aggregation.
-- Filter high-salary employees, then find depts with > 3 such employees
SELECT dept_id, COUNT(*) AS high_earners
FROM employees
WHERE salary > 70000
GROUP BY dept_id
HAVING COUNT(*) > 3;


-- SECTION 2 — Aggregation & GROUP BY

-- Q6. Average salary per department.
SELECT dept_id, AVG(salary) AS avg_salary
FROM employees
GROUP BY dept_id;


-- Q7. Departments with average salary above 60,000.
SELECT dept_id, AVG(salary) AS avg_salary
FROM employees
GROUP BY dept_id
HAVING AVG(salary) > 60000;


-- Q8. Count of employees and total salary per department, including departments with zero employees.
SELECT d.dept_name,
       COUNT(e.emp_id)  AS emp_count,
       COALESCE(SUM(e.salary), 0) AS total_salary
FROM departments d
LEFT JOIN employees e ON e.dept_id = d.dept_id
GROUP BY d.dept_name;

-- Concept: LEFT JOIN + COUNT(e.emp_id) (not COUNT(*)) correctly shows 0 for empty departments.


-- Q9. Find the department with the highest average salary.
SELECT dept_id, AVG(salary) AS avg_salary
FROM employees
GROUP BY dept_id
ORDER BY avg_salary DESC
LIMIT 1;


-- SECTION 3 — JOINs
-- Q10. List all employees with their department name.

SELECT e.name, d.dept_name
FROM employees e
INNER JOIN departments d ON e.dept_id = d.dept_id;


-- Q11. List every department, even those with no employees.
SELECT d.dept_name, e.name
FROM departments d
LEFT JOIN employees e ON e.dept_id = d.dept_id;


-- Q12. Find employees who have no manager assigned.
SELECT e.name
FROM employees e
LEFT JOIN employees m ON e.manager_id = m.emp_id
WHERE m.emp_id IS NULL;

-- Same as WHERE manager_id IS NULL, but this pattern generalizes (anti-join).


-- Q13. Find customers who never placed an order.
SELECT c.customer_id, c.name
FROM customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id
WHERE o.order_id IS NULL;


-- Q14. Explain INNER vs LEFT vs RIGHT vs FULL vs CROSS JOIN.
-- Join	Returns
-- INNER	Rows matching in both tables
-- LEFT	All rows from left + matches from right (NULLs if none)
-- RIGHT	All rows from right + matches from left
-- FULL	All rows from both sides
-- CROSS	Cartesian product (m × n)


-- SECTION 4 — Subqueries
-- Q15. Employees earning more than the company average.

SELECT name, salary
FROM employees
WHERE salary > (SELECT AVG(salary) FROM employees);


-- Q16. Employees earning more than their department's average.

SELECT e.name, e.salary, e.dept_id
FROM employees e
WHERE e.salary > (
    SELECT AVG(salary)
    FROM employees
    WHERE dept_id = e.dept_id
);
-- Concept: Correlated subquery — inner query re-evaluates per outer row.


-- Q17. Departments with at least one employee earning > 100,000.
SELECT dept_name
FROM departments
WHERE dept_id IN (
    SELECT DISTINCT dept_id FROM employees WHERE salary > 100000
);


-- SECTION 5 — CTEs (WITH)
-- Q18. Rewrite Q16 using a CTE.
WITH dept_avg AS (
    SELECT dept_id, AVG(salary) AS avg_sal
    FROM employees
    GROUP BY dept_id
)
SELECT e.name, e.salary, e.dept_id
FROM employees e
JOIN dept_avg d ON e.dept_id = d.dept_id
WHERE e.salary > d.avg_sal;


-- Q19. Find the top 2 highest-paid employees per department.
WITH ranked AS (
    SELECT name, dept_id, salary,
           ROW_NUMBER() OVER (PARTITION BY dept_id ORDER BY salary DESC) AS rn
    FROM employees
)
SELECT * FROM ranked WHERE rn <= 2;


-- SECTION 6 — Window Functions (very common in interviews)
-- Q20. Rank employees by salary within each department.
SELECT name, dept_id, salary,
       RANK() OVER (PARTITION BY dept_id ORDER BY salary DESC) AS rnk
FROM employees;

-- Q21. Difference between ROW_NUMBER, RANK, and DENSE_RANK?
-- Function	Ties handled how?	Example (values 100,100,90)
-- ROW_NUMBER	Arbitrary tiebreak	            1, 2, 3
-- RANK	        Same rank, then gap	            1, 1, 3
-- DENSE_RANK	Same rank, no gap	            1, 1, 2
SELECT salary,
       ROW_NUMBER()  OVER (ORDER BY salary DESC) AS rn,
       RANK()        OVER (ORDER BY salary DESC) AS rk,
       DENSE_RANK()  OVER (ORDER BY salary DESC) AS dr
FROM employees;


-- Q22. Running total of order amounts per customer by date.
SELECT customer_id, order_date, amount,
       SUM(amount) OVER (
           PARTITION BY customer_id
           ORDER BY order_date
           ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
       ) AS running_total
FROM orders;


-- Q23. Month-over-month sales growth.
WITH monthly AS (
    SELECT DATE_TRUNC('month', order_date) AS mth,
           SUM(amount) AS total
    FROM orders
    GROUP BY 1
)
SELECT mth, total,
       LAG(total) OVER (ORDER BY mth) AS prev_month,
       total - LAG(total) OVER (ORDER BY mth) AS growth
FROM monthly
ORDER BY mth;
-- Concept: LAG/LEAD for previous/next row — the standard growth-rate interview question.


-- Q24. Find duplicate emails in a customers table.
SELECT email, COUNT(*) AS cnt
FROM customers
GROUP BY email
HAVING COUNT(*) > 1;

-- Or keep the earliest row per email:
DELETE FROM customers
WHERE customer_id NOT IN (
    SELECT MIN(customer_id) FROM customers GROUP BY email
);


-- SECTION 7 — Set Operations
-- Q25. Emails that appear in both customers and subscribers.
SELECT email FROM customers
INTERSECT
SELECT email FROM subscribers;

-- Q26. All unique names from employees and contractors.
SELECT name FROM employees
UNION
SELECT name FROM contractors;
-- Difference: UNION removes dupes, UNION ALL keeps them (faster).


-- SECTION 8 — Date / Time
-- Q27. Employees hired in the last 90 days.
SELECT * FROM employees
WHERE hire_date >= CURRENT_DATE - INTERVAL '90 days';


-- Q28. Orders per day, last 7 days.
SELECT DATE(order_date) AS day, COUNT(*) AS orders
FROM orders
WHERE order_date >= CURRENT_DATE - INTERVAL '7 days'
GROUP BY DATE(order_date)
ORDER BY day;


-- Q29. Customers who signed up but never placed an order in their first 30 days.
SELECT c.customer_id
FROM customers c
LEFT JOIN orders o
  ON o.customer_id = c.customer_id
 AND o.order_date <= c.signup_date + INTERVAL '30 days'
WHERE o.order_id IS NULL;

-- Concept: Put the time condition in the ON clause, not WHERE — otherwise the LEFT JOIN collapses to INNER.


-- SECTION 9 — String / Conditional
-- Q30. Categorize salaries into bands.
SELECT name, salary,
       CASE
         WHEN salary >= 100000 THEN 'high'
         WHEN salary >= 60000  THEN 'mid'
         ELSE 'low'
       END AS band
FROM employees;


-- Q31. Concatenate full name and show length.
SELECT CONCAT(first_name, ' ', last_name) AS full_name,
       LENGTH(CONCAT(first_name, last_name)) AS name_len
FROM employees;



-- Q32. Replace NULL salary with 0.
SELECT name, COALESCE(salary, 0) AS salary FROM employees;


-- SECTION 10 — NULL Semantics (frequent trick questions)
-- Q33. Why does this return 0 rows?
SELECT * FROM employees WHERE salary <> 50000;
-- If any row has salary IS NULL, that row evaluates to NULL (unknown) and is excluded. To include it:
WHERE salary <> 50000 OR salary IS NULL;


-- Q34. What does NULL = NULL return? What about NULL IS NULL?
-- NULL = NULL → NULL (unknown)
-- NULL IS NULL → TRUE


-- Q35. Why might COUNT(*) and COUNT(column) differ?
SELECT COUNT(*), COUNT(manager_id) FROM employees;
-- COUNT(*) counts all rows; COUNT(col) counts non-NULL values in that column.


-- SECTION 11 — Indexes & Performance
-- Q36. How would you speed up this query?
SELECT * FROM orders WHERE customer_id = 42 AND status = 'paid';
-- Answer: Create a composite index in the order the columns are most selective/used:
CREATE INDEX idx_orders_cust_status ON orders(customer_id, status);
-- Concept: Leftmost prefix rule — (customer_id, status) also helps queries filtering only on customer_id, but not only on status.


-- Q37. Why is WHERE UPPER(email) = 'A@X.COM' slow even with an index on email?
-- Index on email is not used because you're applying a function to the column. Fixes:
-- Store normalized values.
-- Or use a functional index:
CREATE INDEX idx_email_upper ON customers(UPPER(email));


-- Q38. EXPLAIN — how do you read a query plan?
-- Look for:
-- Seq Scan vs Index Scan vs Bitmap Heap Scan
-- Estimated vs actual rows
-- Cost of sub-joins
-- Nested Loop (bad for large sets), Hash Join (good for large), Merge Join


-- Q39. What is a covering index?
-- An index that includes all columns the query needs, so the DB reads only the index (no table lookup):
CREATE INDEX idx_cover ON orders(customer_id) INCLUDE (amount, status);


-- SECTION 12 — Normalization / Schema Design
-- 1NF: atomic values, no repeating groups.
-- 2NF: no partial dependency (product/price depend on the order-product pair).
-- 3NF: no transitive dependency (city depends on customer, not order).

-- Q41. When would you denormalize?
-- Heavy read workloads (analytics/OLAP)
-- Reporting tables, materialized views
-- When JOIN cost > storage cost


-- SECTION 13 — Transactions & Constraints
-- Q42. Write a transaction that transfers 100 from account A to B, safe against partial failure.

BEGIN;
UPDATE accounts SET balance = balance - 100 WHERE id = 'A';
UPDATE accounts SET balance = balance + 100 WHERE id = 'B';
COMMIT;


-- Wrap in BEGIN ... COMMIT, roll back on error. COMMIT only after both succeed.


-- Q43. What are the ACID properties?
-- Atomicity — all or nothing
-- Consistency — valid state to valid state
-- Isolation — concurrent txns don't interfere
-- Durability — committed data survives crash



-- Q44. Two users book the same seat — how do you prevent double-booking?
BEGIN;
SELECT * FROM seats WHERE id = 5 FOR UPDATE;  -- row lock
-- check seat is free
UPDATE seats SET booked_by = 'user1' WHERE id = 5;
COMMIT;

-- Concept: row-level locks via FOR UPDATE, or a UNIQUE constraint on (seat_id, booking_date).


-- SECTION 14 — Advanced / Tricky
-- Q45. Find the second-highest salary (two ways).
-- Way 1: subquery
SELECT MAX(salary) FROM employees
WHERE salary < (SELECT MAX(salary) FROM employees);

-- Way 2: window
SELECT DISTINCT salary FROM (
    SELECT salary, DENSE_RANK() OVER (ORDER BY salary DESC) AS r
    FROM employees
) t WHERE r = 2;


-- Q46. Find customers whose total order amount is greater than the average customer's total.
WITH cust_total AS (
    SELECT customer_id, SUM(amount) AS total
    FROM orders GROUP BY customer_id
)
SELECT * FROM cust_total
WHERE total > (SELECT AVG(total) FROM cust_total);


-- Q47. Consecutive-days login problem — find users who logged in 3+ days in a row.
WITH d AS (
    SELECT user_id, login_date,
           login_date - INTERVAL '1 day' * ROW_NUMBER()
             OVER (PARTITION BY user_id ORDER BY login_date) AS grp
    FROM logins
)
SELECT user_id, MIN(login_date) AS start, MAX(login_date) AS end
FROM d
GROUP BY user_id, grp
HAVING COUNT(*) >= 3;
-- Classic "gaps & islands" pattern — ROW_NUMBER subtracted from date gives a group key.


-- Q48. Median salary per department.
SELECT DISTINCT dept_id,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY salary)
         OVER (PARTITION BY dept_id) AS median_salary
FROM employees;


-- Q49. Find products with no sales in the last 30 days.
SELECT p.product_id, p.name
FROM products p
LEFT JOIN order_items oi ON oi.product_id = p.product_id
LEFT JOIN orders o
  ON o.order_id = oi.order_id
 AND o.order_date >= CURRENT_DATE - INTERVAL '30 days'
WHERE o.order_id IS NULL;



-- Q50. Pivot: revenue by month across product categories.
SELECT DATE_TRUNC('month', o.order_date) AS month,
       SUM(CASE WHEN p.category = 'Electronics' THEN oi.quantity*oi.unit_price END) AS electronics,
       SUM(CASE WHEN p.category = 'Clothing'    THEN oi.quantity*oi.unit_price END) AS clothing,
       SUM(CASE WHEN p.category = 'Books'       THEN oi.quantity*oi.unit_price END) AS books
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
JOIN products p     ON p.product_id = oi.product_id
GROUP BY 1
ORDER BY 1;



-- Interview Tip Summary
-- Always clarify NULLs in your WHERE clauses — it's the #1 silent bug.
-- Left-join anti-patterns: put filters in ON not WHERE when using LEFT JOIN.
-- Top-N per group → ROW_NUMBER inside a CTE.
-- Growth/ratios → LAG/LEAD or SUM(...) OVER.
-- Gaps & islands → ROW_NUMBER subtracted from date.
-- Performance: index selectivity, leftmost prefix, avoid functions on indexed columns, prefer EXISTS over IN for large subqueries.