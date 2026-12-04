
// sample collections

// employees     { _id, name, dept_id, salary, manager_id, hire_date }
// departments   { _id, dept_name, location }
// orders        { _id, customer_id, order_date, amount, status, items: [] }
// customers     { _id, name, city, signup_date, email }
// products      { _id, name, category, price }
// logins        { _id, user_id, login_date }



// SECTION 0 — Mental Model Shift (read this first)
// PostgreSQL	MongoDB
// Database	Database
// Schema	(not enforced unless you add validator)
// Table	Collection
// Row	Document (BSON/JSON-like)
// Column	Field
// JOIN	$lookup (aggregation only)
// GROUP BY	$group
// WHERE	$match
// SELECT a,b	$project
// ORDER BY	$sort
// LIMIT	$limit
// Index	same idea, createIndex
// Primary key	_id (auto-generated ObjectId)
// Transaction	multi-doc transactions (since 4.0)
// Key shift: In Postgres you normalize then JOIN. In Mongo you embed related data (arrays/objects)
//  to avoid JOINs, and use $lookup only when necessary.


// SECTION 1 — Basics (find, projection, sort, limit)
// Q1. Find all employees earning between 50,000 and 80,000, sorted by salary descending.
// 📘 Concept: find(filter, projection) is your SELECT ... WHERE. $gte/$lte/$gt/$lt are comparison 
// operators. sort({ field: 1 }) = ascending, -1 = descending.

db.employees.find(
  { salary: { $gte: 50000, $lte: 80000 } },
  { name: 1, salary: 1, _id: 0 }   // projection: include name, salary; exclude _id
).sort({ salary: -1 });
// Postgres note: $gte = >=. There's no BETWEEN — combine two operators.


// Q2. Find employees whose manager_id is null.
// 📘 Concept: BSON distinguishes null (explicit null) from missing field. { manager_id: null } matches both
//  null and missing. To match only explicit null:

db.employees.find({ manager_id: null });        // null OR missing
db.employees.find({ manager_id: { $exists: false } }); // missing only

// Postgres note: No IS NULL — you just compare to null.


// Q3. Get distinct cities from customers.
// 📘 Concept: .distinct(field) returns a unique-value array — very fast, index-friendly.


// Q4. Employees whose name starts with 'A' and contains 'n'.
// 📘 Concept: Regex works like Postgres LIKE but with full regex power. Anchor with ^ for index-friendly 
// prefix search.
db.employees.find({ name: { $regex: "^A.*n", $options: "i" } });

// Postgres note: $regex ≈ LIKE/~. Prefix-anchored regex (^A) can use an index;
//  unanchored cannot — same as Postgres.


// Q5. WHERE vs HAVING equivalent in Mongo?
// 📘 Concept: Mongo doesn't have HAVING as a keyword. Instead, use the aggregation pipeline:
//  $match before $group = WHERE; a second $match after $group = HAVING.
db.employees.aggregate([
  { $match: { salary: { $gt: 70000 } } },         // WHERE
  { $group: { _id: "$dept_id", high_earners: { $sum: 1 } } },
  { $match: { high_earners: { $gt: 3 } } }        // HAVING
]);


// SECTION 2 — Aggregation Pipeline (the heart of Mongo)
// 📘 Concept: The aggregation pipeline is a sequence of stages that transform documents:

// db.collection.aggregate([ stage1, stage2, ... ])

// Common stages:

// Stage	SQL equivalent
// $match	WHERE
// $group	GROUP BY
// $project	SELECT
// $sort	ORDER BY
// $limit/$skip	LIMIT/OFFSET
// $lookup	LEFT OUTER JOIN
// $unwind	explode array (no direct SQL equiv)
// $addFields/$set	SELECT a+b AS c
// $count	COUNT(*)
// $facet	run multiple sub-pipelines at once


// Q6. Average salary per department.
db.employees.aggregate([
  { $group: { _id: "$dept_id", avg_salary: { $avg: "$salary" } } }
]);
// Postgres note: _id is your group key. Field references prefixed with $.


// Q7. Departments with average salary above 60,000.
db.employees.aggregate([
  { $group: { _id: "$dept_id", avg_salary: { $avg: "$salary" } } },
  { $match: { avg_salary: { $gt: 60000 } } }
]);


// Q8. Count employees and total salary per department — including empty departments.
// 📘 Concept: Combine with $lookup (SQL's LEFT JOIN) from departments side. $ifNull handles missing numbers.
db.departments.aggregate([
  { $lookup: {
      from: "employees",
      localField: "_id",
      foreignField: "dept_id",
      as: "emps"
  }},
  { $project: {
      _id: 0,
      dept_name: 1,
      emp_count: { $size: "$emps" },
      total_salary: { $sum: "$emps.salary" }
  }}
]);


// Q9. Department with highest average salary.
db.employees.aggregate([
  { $group: { _id: "$dept_id", avg_salary: { $avg: "$salary" } } },
  { $sort: { avg_salary: -1 } },
  { $limit: 1 }
]);


// SECTION 3 — $lookup (the "JOIN")
// 📘 Concept: $lookup attaches matched documents as an array field. It's the closest thing to LEFT JOIN. It only works in aggregation, not find.
// { $lookup: {
//     from: "departments",          // the "right" collection
//     localField: "dept_id",        // field in employees
//     foreignField: "_id",          // matching field in departments
//     as: "dept_info"               // new array field
// }}
// Postgres note: Always a LEFT join semantics. Combine with $unwind to flatten the array if you want one output row per match.


// Q10. List all employees with their department name.
db.employees.aggregate([
  { $lookup: {
      from: "departments",
      localField: "dept_id",
      foreignField: "_id",
      as: "dept"
  }},
  { $unwind: { path: "$dept", preserveNullAndEmptyArrays: true } },
  { $project: { name: 1, dept_name: "$dept.dept_name", _id: 0 } }
]);
// $unwind as "explode an array into individual documents.


// Q11. Every department, even those with no employees.
// Do it from the departments side (Q8 already shows this). Below is the flat version:
db.departments.aggregate([
  { $lookup: {
      from: "employees",
      localField: "_id",
      foreignField: "dept_id",
      as: "employees"
  }},
  { $unwind: { path: "$employees", preserveNullAndEmptyArrays: true } },
  { $project: { dept_name: 1, "employees.name": 1, _id: 0 } }
]);


// Q12. Customers who never placed an order (anti-join).
// 📘 Concept: Anti-join = $lookup then $match where the joined array is empty ({ field: { $size: 0 } } or $eq: []).
db.customers.aggregate([
  { $lookup: {
      from: "orders",
      localField: "_id",
      foreignField: "customer_id",
      as: "orders"
  }},
  { $match: { orders: { $size: 0 } } },
  { $project: { name: 1, _id: 1 } }
]);


// SECTION 4 — Subqueries → pipeline stages
// 📘 Concept: Mongo has no subqueries. You replace them with pipeline stages in sequence, 
// or with $lookup + $pipeline for correlated-style lookups (Mongo 5.0+).

// Q13. Employees earning more than the company average.
const avg = db.employees.aggregate([
  { $group: { _id: null, avg: { $avg: "$salary" } } }
]).toArray()[0].avg;

db.employees.find({ salary: { $gt: avg } });


// Q14. Employees earning more than their department's average.
// 📘 Concept: $lookup with let + pipeline supports correlated subqueries (Mongo 5.0+).
db.employees.aggregate([
  { $lookup: {
      from: "employees",
      let: { dept: "$dept_id", sal: "$salary" },
      pipeline: [
        { $match: { $expr: { $eq: ["$dept_id", "$$dept"] } } },
        { $group: { _id: null, avg: { $avg: "$salary" } } }
      ],
      as: "dept_avg"
  }},
  { $unwind: "$dept_avg" },
  { $match: { $expr: { $gt: ["$salary", "$dept_avg.avg"] } } },
  { $project: { name: 1, salary: 1, dept_id: 1 } }
]);

// SECTION 5 — $unwind (explode arrays — Mongo-only concept)
// 📘 Concept: $unwind turns { items: [a, b, c] } into three documents, one per element. 
// This is the Mongo answer to why didn't we normalize? — you model one-to-many as arrays, 
// then $unwind when you need row-per-item.

// Q15. Total revenue per product from orders that have an embedded items array.
db.orders.aggregate([
  { $unwind: "$items" },
  { $group: {
      _id: "$items.product_id",
      revenue: { $sum: { $multiply: ["$items.quantity", "$items.unit_price"] } }
  }},
  { $sort: { revenue: -1 } }
]);


// SECTION 6 — Window functions ($setWindowFields)
// 📘 Concept: Introduced in Mongo 5.0. Mirrors SQL window functions. You specify partitionBy (PARTITION BY) 
// and sortBy (ORDER BY), then an operator like $rank, $denseRank, $rowNumber, $sum, $avg.

// { $setWindowFields: {
//     partitionBy: "$dept_id",
//     sortBy:      { salary: -1 },
//     output:      { rank: { $rank: {} } }
// }}


// Q16. Rank employees by salary within each department.
db.employees.aggregate([
  { $setWindowFields: {
      partitionBy: "$dept_id",
      sortBy: { salary: -1 },
      output: { rnk: { $rank: {} } }
  }}
]);


// Q17. Top 2 highest-paid per department.
db.employees.aggregate([
  { $setWindowFields: {
      partitionBy: "$dept_id",
      sortBy: { salary: -1 },
      output: { rn: { $rank: {} } }
  }},
  { $match: { rn: { $lte: 2 } } }
]);



// Q18. Running total of order amount per customer by date.
db.orders.aggregate([
  { $setWindowFields: {
      partitionBy: "$customer_id",
      sortBy: { order_date: 1 },
      output: {
        running_total: {
          $sum: "$amount",
          window: { documents: ["unbounded", "current"] }
        }
      }
  }}
]);
// Postgres note: documents: ["unbounded","current"] = ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW.


// Q19. Month-over-month sales growth.
// 📘 Concept: Use $setWindowFields with a $shift-like operator — in Mongo 5.0+ 
// it's $shift (available 5.0.8+), or emulate with $push+$arrayElemAt.
db.orders.aggregate([
  { $group: {
      _id: { y: { $year: "$order_date" }, m: { $month: "$order_date" } },
      total: { $sum: "$amount" }
  }},
  { $sort: { "_id.y": 1, "_id.m": 1 } },
  { $setWindowFields: {
      sortBy: { "_id.y": 1, "_id.m": 1 },
      output: {
        prev_month: { $shift: { output: "$total", by: -1, default: null } }
      }
  }},
  { $addFields: { growth: { $subtract: ["$total", "$prev_month"] } } }
]);


// Q20. ROW_NUMBER vs RANK vs DENSE_RANK in Mongo.
// { output: {
//     rn: { $documentNumber: {} },   // ROW_NUMBER
//     rk: { $rank: {} },             // RANK (gaps on ties)
//     dr: { $denseRank: {} }         // DENSE_RANK (no gaps)
// }}



// SECTION 7 — Duplicates & cleaning
// Q21. Find duplicate emails.
// 📘 Concept: $group + $match count > 1.

db.customers.aggregate([
  { $group: { _id: "$email", cnt: { $sum: 1 } } },
  { $match: { cnt: { $gt: 1 } } }
]);



// Q22. Delete duplicates, keep earliest per email.
// 📘 Concept: Two idioms — either unique index + deleteMany or group then deleteByIds.
// Add unique index first (safe after cleaning)
db.customers.createIndex({ email: 1 }, { unique: true });

// Find dupes
const dupes = db.customers.aggregate([
  { $sort: { _id: 1 } },
  { $group: { _id: "$email", ids: { $push: "$_id" } } },
  { $match: { "ids.1": { $exists: true } } }
]).toArray();

for (const d of dupes) {
  const keep = d.ids[0];
  const remove = d.ids.slice(1);
  db.customers.deleteMany({ _id: { $in: remove } });
}



// SECTION 8 — Dates
// 📘 Concept: Dates are BSON Date objects, not strings. $dateTrunc, $dateSubtract, $dateAdd, $year,
//  $month are aggregation-only. In find() you filter by new Date(...).

// Q23. Employees hired in the last 90 days.
const cutoff = new Date(Date.now() - 90 * 24 * 60 * 60 * 1000);
db.employees.find({ hire_date: { $gte: cutoff } });


// Q24. Orders per day, last 7 days.
db.orders.aggregate([
  { $match: { order_date: { $gte: new Date(Date.now() - 7*24*3600*1000) } } },
  { $group: {
      _id: { $dateTrunc: { date: "$order_date", unit: "day" } },
      orders: { $sum: 1 }
  }},
  { $sort: { _id: 1 } }
]);


// Q25. Customers who never ordered within 30 days of signup.
// 📘 Concept: $lookup with a sub-pipeline using $expr + $dateAdd to encode the correlated time window.

db.customers.aggregate([
  { $lookup: {
      from: "orders",
      let: { cid: "$_id", start: "$signup_date" },
      pipeline: [
        { $match: { $expr: {
            $and: [
              { $eq: ["$customer_id", "$$cid"] },
              { $lte: ["$order_date",
                       { $dateAdd: { startDate: "$$start", unit: "day", amount: 30 } }] }
            ]
        }}}
      ],
      as: "early_orders"
  }},
  { $match: { early_orders: { $size: 0 } } }
]);



// SECTION 9 — String / Conditional
// 📘 Concept: All string functions live in the aggregation world 
// ($concat, $toUpper, $substr, $split). find() can't compute new fields — use $project/$addFields.

// Q26. Categorize salaries into bands.

db.employees.aggregate([
  { $project: {
      name: 1, salary: 1,
      band: { $switch: {
        branches: [
          { case: { $gte: ["$salary", 100000] }, then: "high" },
          { case: { $gte: ["$salary", 60000]  }, then: "mid" }
        ],
        default: "low"
      }}
  }}
]);


// Q28. Replace null salary with 0.
// 📘 Concept: $ifNull = COALESCE.
db.employees.aggregate([
  { $project: { name: 1, salary: { $ifNull: ["$salary", 0] } } }
]);


// Q29. What's the difference between null and missing field?
// Answer: In BSON, a field can be:

// Present with value null → { manager_id: null }

// Absent → { name: "x" } (no manager_id)

// { manager_id: null } matches both. { manager_id: { $exists: false } } 
// matches only missing. { manager_id: { $type: "null" } } matches only explicit null.


// Q30. Why might { salary: { $ne: 50000 } } behave unexpectedly?
// Answer: $ne: 50000 also matches documents where salary is missing — because "not equal" is 
// true when the field doesn't exist. If you want "has salary AND not 50000":
// js
// db.employees.find({ salary: { $exists: true, $ne: 50000 } });
// Postgres note: In SQL, NULL <> 50000 is NULL (unknown) → excluded. Mongo includes missing here. 
// This is the biggest semantic trap.


// Q31. $count vs $size.
// $size: "$array" → length of an array field
// $count (stage) → aggregate document count
// $sum: 1 inside $group → count of docs per group



// SECTION 11 — Indexes & Performance
// 📘 Concept: Mongo indexes are B-tree — same idea as Postgres. Compound indexes follow the 
// leftmost-prefix rule. Queries log the winning plan in explain("executionStats").

// Q32. Speed up { customer_id: 42, status: "paid" }.
// js
// db.orders.createIndex({ customer_id: 1, status: 1 });
// Postgres note: Same idea as a composite index — column order matters, and this index 
// also serves customer_id-only queries.


// Q33. Why is { $regex: "^A.*n" } fast but { $regex: "n" } slow?
// Answer: Only prefix-anchored regex (^A) can use an index — Mongo seeks on the index prefix.
//  Unanchored regex requires a collection scan.


// Q34. How do you read explain()?
// db.orders.find({ customer_id: 42 }).explain("executionStats");
// Look at:
// winningPlan.stage → IXSCAN (good) vs COLLSCAN (bad)
// executionStats.totalDocsExamined vs nReturned (want them close)
// executionStats.executionTimeMillis
// Postgres note: Roughly maps to Index Scan vs Seq Scan and rows examined vs returned.



// What is a TTL index (Mongo-only)?
// 📘 Concept: Documents auto-delete after N seconds. Great for sessions, caches, logs.

// js
// db.sessions.createIndex({ createdAt: 1 }, { expireAfterSeconds: 3600 });


//  What is a sparse index vs partial index?
// Sparse: only docs where field exists.
// Partial: only docs matching an expression. Prefer partial — more flexible.



// Q41. Embed vs reference — rules of thumb.
// Situation	    Decision
// 1:few,           always-read-together	Embed array
// 1:many           (thousands)	Reference
// m:n,             need queries from both sides	Reference
// Updates frequent on child	Reference (avoid doc-rewrite)
// Data is bounded & small	    Embed
// Atomicity needed on both	    Embed (single-doc atomic)


// Model an order with line items.
// Answer: Embed items — they're always read with the order and bounded (~a few dozen).

// js
// { _id, customer_id, order_date, status,
//   items: [ { product_id, quantity, unit_price } ] }
// Q43. Model a blog with comments.
// Answer: If comments can be thousands, reference (separate comments collection with post_id). If usually < 100, embed with $slice to cap array size.

// Q44. What is the 16MB document limit and why does it matter?
// Answer: BSON documents cannot exceed 16MB. This caps embedded arrays. If an array might grow unbounded → reference instead, or use the bucket pattern (group fixed-size items per doc)



// What's the bucket pattern / outlier pattern?
// Bucket: group many small events into one doc (e.g., 200 sensor readings per doc) → fewer index entries, faster range reads.

// Outlier: a few docs have huge arrays. Store the first N in the main doc, overflow to an "overflow" collection.



// SECTION 13 — Transactions & Atomicity
// 📘 Concept: Before Mongo 4.0 there were no multi-document transactions — you designed schemas to keep 
// atomic operations in one document. Now you have them but should still prefer embedding.


// Transfer $100 between two accounts transactionally.
const session = db.getMongo().startSession();
session.startTransaction();
try {
  const accounts = session.getDatabase("bank").accounts;
  accounts.updateOne({ _id: "A" }, { $inc: { balance: -100 } });
  accounts.updateOne({ _id: "B" }, { $inc: { balance:  100 } });
  session.commitTransaction();
} catch (e) {
  session.abortTransaction();
  throw e;
} finally {
  session.endSession();
}


// Median salary per department.
// 📘 Concept: $median accumulator (Mongo 7.0+) or manual percentile.
db.employees.aggregate([
  { $group: {
      _id: "$dept_id",
      median: { $median: { input: "$salary", method: "approximate" } }
  }}
]);


// Q57. What is a replica set?
// Answer: 3+ nodes: 1 primary (writes), N secondaries (async replication). Failover promotes a secondary. Enables transactions, read preference, and durability.
// Postgres note: ≈ streaming replication + automatic failover, but with native election.

// Q58. What is sharding?
// Answer: Horizontal partition across shards by a shard key. Each shard is itself a replica set. Choose shard keys with:
// High cardinality
// Even write distribution (avoid monotonic like _id)
// Query locality (most queries should hit few shards)



// Read preference modes.
// primary (default) — strongly consistent
// primaryPreferred — read from primary, fall back to secondary
// secondary — eventually consistent, offloads primary
// nearest — lowest latency