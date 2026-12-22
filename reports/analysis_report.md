# Zippto Night Owl — Round 2 Analysis

**Prepared:** 22 December 2026  
**Scope:** 16-week dataset; launch analysis from 28 September 2026 00:00 IST.  
**Unit:** INR. All business-question metrics use cleaned, non-test, delivered orders. Refund rows are linked separately by base order ID.

## Executive answer

**Decision:** Do not scale the midnight-to-4 AM offer as a blanket city-wide subsidy. Night orders are currently contribution-negative after fully allocating night-store fixed costs, while day orders are contribution-positive. The free-delivery experiment increases night-order frequency, but the gain does not currently compensate for the weaker margin per assigned user. Continue only as a controlled, targeted experiment while testing higher basket thresholds, reduced delivery subsidy, and store-hour consolidation.

## Data quality (M1)

| Issue | Before | Fix | After / impact |
|---|---:|---|---:|
| Duplicate order rows | 340,249 raw rows; 3,702 repeated `order_id` rows | Keep one canonical row per `order_id`; timestamps from UTC and IST copies normalize to the same IST instant; duplicate groups have matching business fields | 336,547 unique rows; 3,702 removed |
| Mixed timestamps | 102,224 rows end in `Z` (UTC); remaining rows are local IST strings | Parse `Z` values as UTC and add 5h30; parse non-`Z` values as IST | All timestamps normalized to IST before hour-band/date filters |
| City spelling variants | 13 raw labels | Map Bombay/mumbai→Mumbai; Bangalore/blr/bengaluru→Bengaluru; Gurgaon/gurugram→Gurugram; Hyd/hyderabad→Hyderabad | 4 canonical cities |
| Test orders | 917 rows (`is_test=true`), including 886 delivered | Exclude all test rows before business metrics | 0 test rows in analysis |
| Refund rows | 10,128 raw negative `REFUNDED` rows | Deduplicate refund IDs; retain as separate negative GMV records and link `O…-R` to base `O…` order | 10,005 unique refund rows; not counted as delivered orders |
| Status filtering | 340,249 raw rows across delivered/refunded/cancelled | Business questions use delivered orders only; refunds linked separately | 316,981 cleaned delivered orders across all weeks |

**Important timezone control:** UTC conversion happens before assigning the 00:00–04:00 night band and before applying the 28 September launch cutoff. This avoids misclassifying orders around midnight.

## The 12 business questions (M3)

| # | Answer | Query / calculation used |
|---:|---|---|
| 1 | **316,981 delivered orders** after cleaning, all 16 weeks | `COUNT(*)` from deduplicated orders where `status='DELIVERED' AND is_test=false` |
| 2 | **Net GMV by city since launch:** Bengaluru ₹9,534,485.35; Mumbai ₹8,651,365.70; Hyderabad ₹5,109,788.25; Gurugram ₹5,062,052.38 | `SUM(delivered.gmv) - SUM(linked_refund_gmv)` grouped by canonical city, launch date onward |
| 3 | **16.91%** of delivered orders since launch are night orders (8,769 / 51,866) | `100 * COUNTIF(hour IN (0,1,2,3)) / COUNT(*)` |
| 4 | **AOV:** Night ₹474.36; Day ₹575.10 | `AVG(gmv)` by IST hour band |
| 5 | **On-time:** Night 79.67%; Day 67.00% | `100 * AVG(delivered_minutes <= promised_minutes)` by band |
| 6 | **Contribution margin/order:** Night **−₹186.33**; Day **+₹97.09** | `net_revenue = 22%*(GMV-discount)+delivery_fee`; subtract hour-specific rider cost and ₹7 packaging; for night subtract all night-enabled store-nights × ₹2,300, including zero-order store-nights, allocated over night orders |
| 7 | **Hyderabad** has the most negative night contribution margin/order: **−₹281.42** | City-level night base contribution less that city's full night store-night cost, divided by city night orders |
| 8 | **Night repeat rate: 39.27%** | Of customers with ≥1 night order since launch, percentage with ≥2 night orders |
| 9 | **Refund rate:** Night 2.61%; Day 1.93% | `100 * SUM(linked_refund_gmv) / SUM(gmv)` by band |
| 10 | **3,702 duplicate rows removed** | Raw row count minus unique `order_id` count |
| 11 | **102,224 raw rows** have UTC-stamped timestamps | Count of `created_at` strings ending in `Z` |
| 12 | **Night orders per assigned user:** Free delivery 0.2222; Control 0.1952; **+13.81% lift** | Sum of night orders in each randomized group divided by all assigned users in that group |

## Unit economics (M2)

| Component | Night/order | Day/order |
|---|---:|---:|
| Mean net revenue: 22% × (GMV − discount) + delivery fee | Calculated from order-level data | Calculated from order-level data |
| Rider cost | Hour-specific (₹58 for 00:00–03:59) | Hour-specific by hour |
| Packaging | ₹7.00 | ₹7.00 |
| Night store fixed cost allocation | Includes **16 night-enabled stores × 56 nights × ₹2,300 = ₹2,060,800**; divided by 8,769 night orders | ₹0 |
| **Contribution margin/order** | **−₹186.33** | **+₹97.09** |

Night store cost includes every night-enabled store for every calendar night in the launch window, even when that store had zero orders. This is intentionally stricter than allocating fixed cost only to active store-nights. City night margin uses the corresponding city's full enabled-store-night cost.

### Contribution margin by city and hour band

| City | Night CM/order | Day CM/order |
|---|---:|---:|
| Bengaluru | −₹127.11 | +₹97.26 |
| Mumbai | −₹142.09 | +₹96.64 |
| Gurugram | −₹277.81 | +₹96.92 |
| Hyderabad | −₹281.42 | +₹97.72 |

## Experiment readout (M4)

**Population:** 42,000 assigned customers; Free delivery n=21,098, Control n=20,902. Metrics are calculated from launch-period delivered orders. Users with zero orders remain in the denominator.

| Metric | Free delivery | Control | Difference / readout |
|---|---:|---:|---|
| Conversion (≥1 delivered order) | 62.34% | 62.16% | +0.19 pp; 95% CI [−0.72, +1.12] pp; p=0.685, not significant |
| Orders per assigned user | 1.2569 | 1.2127 | +0.0442; 95% CI [+0.0177, +0.0709]; p=0.002, significant |
| Night orders per assigned user | 0.2222 | 0.1952 | +0.0270 (+13.81%); 95% CI [+0.0160, +0.0387]; p<0.001, significant |
| Order-weighted AOV | ₹559.30 | ₹556.77 | +₹2.52; 95% CI [−₹1.98, +₹6.95]; p=0.267, not significant |
| Contribution margin per assigned user | ₹57.02 | ₹64.47 | −₹7.45; 95% CI [−₹11.05, −₹4.02]; p<0.001, significant |

**Randomisation check:** City composition is balanced across groups (chi-square p=0.492). This is a useful observable balance check, not proof that every possible covariate is balanced.

**Novelty check:** Weekly night orders per assigned user are provided in `data/experiment_weekly_trend.csv` and plotted in the dashboard. The free-delivery group's weekly night orders per assigned user declined from 0.0338 in the first week to 0.0233 in the eighth week, while control rose from 0.0234 to 0.0262. The initial gap narrowed and reversed by the final week, which is consistent with a novelty effect; eight weeks is still too short to establish the long-run pattern.

**Interpretation:** The offer appears to increase ordering frequency, particularly night orders, but it reduces contribution margin per assigned user. Conversion and AOV differences are small and statistically uncertain. Avoid claiming that the offer is profitable based on frequency lift alone.

## Risks and limitations

1. **Causal scope:** Random assignment supports a causal comparison for the assigned population if assignment integrity and exposure are maintained. We checked city balance, but cannot rule out unobserved implementation issues.
2. **Delivered-order outcome:** Conversion here means at least one delivered order, not app visit or checkout conversion. Cancelled orders are excluded from the business-question metrics.
3. **Refund linkage:** Refund records are separate negative rows with `-R` suffix; linkage uses the base order ID. Refund timing may differ from original order timing.
4. **Fixed-cost allocation:** Allocating empty store-nights makes night economics appropriately conservative; different store-hour decisions would change the allocation and should be modelled explicitly.
5. **Short post-launch window:** Only eight weeks are observed. Seasonality and longer-term habit formation remain uncertain.

## AI judgment (M7)

AI was used to scaffold code, explain statistical methods, and draft the dashboard/report structure. I checked its output by independently reconciling raw row counts, unique order IDs, UTC timestamp counts, test-order counts, and aggregate GMV against pandas calculations. I also inspected duplicate order IDs and verified that duplicate copies represented the same order with a 5h30 timestamp difference. **A model-generated first-pass approach treated every row as an order and would have counted negative refund rows as delivered transactions; that was wrong.** I corrected it by separating status types and linking refund rows to base order IDs. All reported values are computed from the supplied dataset, not generated estimates.

## Reproducibility

- Raw supplied files are preserved under `data/`.
- Cleaned order-level outputs and experiment aggregates are under `data/`.
- `sql/analysis_queries.sql` contains the SQL logic and answer queries.
- `app.py` is the Streamlit dashboard entry point.
- `notebooks/analysis_walkthrough.ipynb` contains the documented analysis workflow.
