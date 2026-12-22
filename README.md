# Zippto Night Owl — Round 2 submission

A reproducible data-analysis project answering the 12 business questions for Zippto's midnight-to-4 AM launch.

## What's included

- `app.py` — interactive Streamlit dashboard with city, hour-band, week, and experiment-group filters; order-level drill-down and CSV download.
- `data/` — original supplied dataset, cleaned delivered/refund rows, data-quality audit, city alias map, city/hour-band margins, customer-level experiment data, weekly experiment trend, and metric summary.
- `sql/analysis_queries.sql` — SQL definitions and queries for all 12 questions.
- `notebooks/analysis_walkthrough.ipynb` — documented Python analysis workflow.
- `reports/Zippto_Night_Owl_Analysis_Report.pdf` — full report; first page is the CFO memo.
- `reports/analysis_report.md` and `reports/cfo_memo.md` — editable report sources.

## Deploy the dashboard (no terminal required)

1. Create a **public** GitHub repository and upload the contents of this folder.
2. Open Streamlit Community Cloud and choose **New app**.
3. Select your GitHub repository, branch, and `app.py` as the main file.
4. Deploy. The app reads the included cleaned data files; it does not need a separate database or secrets.
5. Open the deployed URL in an incognito/private browser window to verify that it loads without login and that all filters work.

## Report and submission links

- Use the PDF in `reports/` as the public report link (the PDF must be committed to the public repository).
- Use the deployed Streamlit URL as the live dashboard link.
- Use this repository URL as the SQL/notebook link.

## Three-line project description for submission

Cleaned and reconciled 340,249 raw order rows, resolving duplicate IDs, mixed UTC/IST timestamps, city aliases, test orders, and separate refund rows.
Built an interactive Streamlit dashboard and answered all 12 business questions, including fully allocated night-store costs and city-level unit economics.
Evaluated the randomized free-delivery experiment with user-level metrics, bootstrap confidence intervals, city balance checks, and weekly novelty-effect analysis.

## Key finding

Night contribution margin is **−₹186.33/order** after allocating all night-enabled store-nights (including zero-order nights), versus **+₹97.09/order** during the day. Free delivery lifts night orders per assigned user by **13.81%**, but contribution margin per assigned user is lower.

## Important definitions

- Night = 00:00–03:59 IST.
- Since launch = 28 September 2026 00:00 IST onward.
- Business-question metrics use cleaned, non-test, delivered orders. Refund rows are linked separately by base order ID.
- Net revenue = 22% × (GMV − discount) + delivery fee.
- Contribution = net revenue − hour-specific rider cost − ₹7 packaging − night store fixed cost allocation.
- Night store fixed cost = ₹2,300 per night-enabled store per calendar night, including zero-order store-nights.

## Dependencies

See `requirements.txt`. No command-line interaction is required by the dashboard.
