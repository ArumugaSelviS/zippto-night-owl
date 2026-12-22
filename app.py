import json
from pathlib import Path
import pandas as pd
import streamlit as st
import plotly.express as px

ROOT = Path(__file__).parent
DATA = ROOT / "data"

st.set_page_config(page_title="Zippto Night Owl | Unit Economics", page_icon="🦉", layout="wide")

@st.cache_data
def load_data():
    orders = pd.read_csv(DATA / "cleaned_delivered_orders_since_launch.csv", parse_dates=["created_ist"])
    experiment = pd.read_csv(DATA / "experiment_customer_level.csv")
    weekly = pd.read_csv(DATA / "experiment_weekly_trend.csv")
    city_margin = pd.read_csv(DATA / "city_night_margin.csv")
    city_band_margin = pd.read_csv(DATA / "city_hourband_margin.csv")
    metrics = json.loads((DATA / "metrics.json").read_text())
    return orders, experiment, weekly, city_margin, city_band_margin, metrics

orders, experiment, weekly, city_margin, city_band_margin, metrics = load_data()

st.title("🦉 Zippto Night Owl")
st.caption("Are late-night orders making or losing money? | Launch period from 28 Sep 2026 | IST")

with st.sidebar:
    st.header("Dashboard filters")
    cities = ["All"] + sorted(orders.city_clean.dropna().unique().tolist())
    city = st.selectbox("City", cities)
    bands = ["All", "Night", "Day"]
    band = st.selectbox("Hour band", bands)
    weeks = ["All"] + sorted(orders.week.dropna().unique().tolist())
    week = st.selectbox("Week", weeks)
    groups = ["All"] + sorted(orders.experiment_group.dropna().unique().tolist())
    group = st.selectbox("Experiment group", groups)

filtered = orders.copy()
if city != "All":
    filtered = filtered[filtered.city_clean == city]
if band != "All":
    filtered = filtered[filtered.band == band]
if week != "All":
    filtered = filtered[filtered.week == week]
if group != "All":
    filtered = filtered[filtered.experiment_group == group]

def money(v):
    return f"₹{v:,.2f}"

n = len(filtered)
gmv = filtered.gmv.sum() if n else 0
aov = filtered.gmv.mean() if n else 0
margin = filtered.contribution_margin.mean() if n else 0
repeat = (filtered.groupby("customer_id").size().ge(2).mean() * 100) if n else 0
ontime = ((filtered.delivered_minutes <= filtered.promised_minutes).mean() * 100) if n else 0

k1,k2,k3,k4,k5 = st.columns(5)
k1.metric("Delivered orders", f"{n:,}")
k2.metric("GMV", money(gmv))
k3.metric("AOV", money(aov))
k4.metric("Contribution / order", money(margin), delta_color="normal")
k5.metric("On-time", f"{ontime:.1f}%")

st.divider()
left, right = st.columns(2)
with left:
    st.subheader("Orders by hour")
    hour_data = filtered.groupby("hour").agg(orders=("order_id","count"), gmv=("gmv","sum")).reset_index()
    st.plotly_chart(px.bar(hour_data, x="hour", y="orders", labels={"hour":"IST hour","orders":"Orders"}), use_container_width=True)
with right:
    st.subheader("Contribution margin by hour band")
    band_data = filtered.groupby("band").contribution_margin.mean().reset_index()
    st.plotly_chart(px.bar(band_data, x="band", y="contribution_margin", labels={"band":"Hour band","contribution_margin":"₹ / order"}), use_container_width=True)

left, right = st.columns(2)
with left:
    st.subheader("GMV by city")
    city_data = filtered.groupby("city_clean").gmv.sum().sort_values(ascending=False).reset_index()
    st.plotly_chart(px.bar(city_data, x="city_clean", y="gmv", labels={"city_clean":"City","gmv":"GMV (₹)"}), use_container_width=True)
with right:
    st.subheader("Weekly order trend")
    weekly_data = filtered.groupby("week").agg(orders=("order_id","count"), margin=("contribution_margin","mean")).reset_index()
    st.plotly_chart(px.line(weekly_data, x="week", y="orders", markers=True, labels={"week":"Week","orders":"Delivered orders"}), use_container_width=True)

st.subheader("Contribution margin by city and hour band")
st.dataframe(city_band_margin.pivot(index="city_clean", columns="band", values="contribution_margin_per_order").reset_index(),
             use_container_width=True, hide_index=True)
st.caption("Night store fixed costs include every enabled store-night, including nights with no orders. City-specific allocation is used.")
st.subheader("City night margin detail")
st.dataframe(city_margin.sort_values("contribution_margin_per_night_order"), use_container_width=True, hide_index=True)

st.divider()
st.header("Experiment: free delivery vs control")
exp_summary = experiment.groupby("experiment_group").agg(
    assigned_users=("customer_id","count"),
    conversion=("converted","mean"),
    orders_per_user=("orders","mean"),
    night_orders_per_user=("night_orders","mean"),
    total_gmv=("gmv","sum"),
    total_orders=("orders","sum"),
    margin_per_user=("margin","mean")
).reset_index()
exp_summary["aov"] = exp_summary["total_gmv"] / exp_summary["total_orders"]
exp_summary = exp_summary.drop(columns=["total_gmv","total_orders"])
exp_summary["conversion"] *= 100
st.dataframe(exp_summary, use_container_width=True, hide_index=True)
weekly_plot = weekly.copy()
st.plotly_chart(px.line(weekly_plot, x="week", y="night_orders_per_assigned_user", color="experiment_group", markers=True,
                        labels={"week":"Week","night_orders_per_assigned_user":"Night orders / assigned user","experiment_group":"Group"}),
                use_container_width=True)
st.info("Free delivery produced +13.81% night orders per assigned user, but contribution margin per assigned user was lower. Frequency lift alone is not proof of profitable growth.")

st.divider()
st.header("Order-level drill-down")
show_cols = ["order_id","created_ist","city_clean","band","experiment_group","gmv","discount","delivery_fee","refund_gmv","rider_cost","store_cost_alloc","contribution_margin","delivered_minutes","promised_minutes"]
st.dataframe(filtered[show_cols].sort_values("created_ist",ascending=False), use_container_width=True, hide_index=True)
st.download_button("Download filtered orders CSV", filtered[show_cols].to_csv(index=False).encode("utf-8"), "zippto_filtered_orders.csv", "text/csv")

with st.expander("Definitions and methodology"):
    st.markdown("""
    - **Night:** 00:00–03:59 IST. All other hours are day.
    - **Since launch:** 28 September 2026 00:00 IST onward.
    - **Contribution:** 22% × (GMV − discount) + delivery fee − rider cost − ₹7 packaging − allocated night store cost.
    - Night store cost is ₹2,300 per night-enabled store per calendar night, including zero-order store-nights.
    - The experiment denominator includes all assigned users, including users with zero delivered orders.
    - Refunds are separate negative rows linked to original orders by base order ID.
    """)
st.caption("Data source: supplied Zippto Night Owl v1.1 dataset. Currency: INR. Times: IST.")
