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