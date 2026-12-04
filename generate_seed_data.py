"""Generate realistic sample data for the airline reservation database.

All passengers are fictional (random first/last name combinations).
Writes sql/02_seed_data.sql. Re-running gives the same data (fixed random seed).
"""
import random
from datetime import datetime, timedelta

random.seed(7)
out = []
def ins(table, cols, rows):
    vals = []
    for r in rows:
        vals.append("(" + ", ".join("NULL" if v is None else (str(v) if isinstance(v, (int, float)) else "'" + str(v).replace("'", "''") + "'") for v in r) + ")")
    for i in range(0, len(vals), 500):
        out.append(f"INSERT INTO {table} ({', '.join(cols)}) VALUES\n  " + ",\n  ".join(vals[i:i+500]) + ";")

airports = [("SYD", "Sydney Kingsford Smith", "Sydney", "Australia"), ("MEL", "Melbourne Tullamarine", "Melbourne", "Australia"),
            ("BNE", "Brisbane", "Brisbane", "Australia"), ("PER", "Perth", "Perth", "Australia"),
            ("ADL", "Adelaide", "Adelaide", "Australia"), ("CBR", "Canberra", "Canberra", "Australia"),
            ("OOL", "Gold Coast", "Gold Coast", "Australia"), ("AKL", "Auckland", "Auckland", "New Zealand"),
            ("SIN", "Singapore Changi", "Singapore", "Singapore")]
ins("airports", ["airport_code", "name", "city", "country"], airports)

aircraft = [("VH-AA1", "Airbus A320", 150, 12), ("VH-AA2", "Airbus A320", 150, 12), ("VH-AA3", "Boeing 737-800", 162, 12),
            ("VH-AA4", "Boeing 737-800", 162, 12), ("VH-AA5", "Airbus A330-200", 239, 36), ("VH-AA6", "Embraer E190", 96, 0)]
ins("aircraft", ["registration", "model", "economy_seats", "business_seats"], aircraft)

routes = [("SYD", "MEL", 705), ("MEL", "SYD", 705), ("SYD", "BNE", 750), ("BNE", "SYD", 750), ("SYD", "PER", 3290), ("PER", "SYD", 3290),
          ("MEL", "ADL", 650), ("ADL", "MEL", 650), ("SYD", "CBR", 240), ("CBR", "SYD", 240), ("SYD", "OOL", 680), ("OOL", "SYD", 680),
          ("SYD", "AKL", 2160), ("AKL", "SYD", 2160), ("SYD", "SIN", 6290), ("SIN", "SYD", 6290)]
ins("routes", ["origin", "destination", "distance_km"], routes)

# Flights: two weeks over the Christmas peak, 14-27 Dec 2026
plane_for = lambda d: 5 if d > 3000 else (6 if d < 300 else random.choice([1, 2, 3, 4]))
flights, start = [], datetime(2026, 12, 14)
for rid, (o, d, km) in enumerate(routes, start=1):
    per_day = 2 if km < 1000 else 1
    for day in range(14):
        for k in range(per_day):
            dep = start + timedelta(days=day, hours=[7, 12, 18][k] if per_day > 1 else 10, minutes=random.choice([0, 15, 30, 45]))
            dur = timedelta(minutes=int(km / 750 * 60) + 30)
            fare = round(60 + km * 0.11 + random.uniform(-15, 25), 2)
            fn = f"PV{100 + rid * 10 + k}"
            status = random.choices(["Scheduled", "Delayed", "Cancelled"], [95, 4, 1])[0]
            flights.append([fn, rid, plane_for(km), dep.strftime("%Y-%m-%d %H:%M:%S"), (dep + dur).strftime("%Y-%m-%d %H:%M:%S"), fare, status])
ins("flights", ["flight_number", "route_id", "aircraft_id", "departure_time", "arrival_time", "base_fare", "status"], flights)

first = ["Olivia", "Noah", "Charlotte", "Oliver", "Amelia", "Jack", "Isla", "William", "Mia", "Leo", "Ava", "Lucas", "Grace", "Henry",
         "Chloe", "Thomas", "Aanya", "Arjun", "Mei", "Wei", "Sofia", "Mateo", "Zara", "Ethan", "Ruby", "James", "Priya", "Liam", "Ella", "Kai"]
last = ["Smith", "Nguyen", "Brown", "Wilson", "Taylor", "Patel", "Chen", "Singh", "Martin", "Lee", "Kelly", "Walker", "Harris", "Ryan",
        "Wang", "Khan", "Murphy", "Lopez", "Thompson", "White", "Kumar", "Li", "Clarke", "Young", "Evans"]
passengers = []
for i in range(1, 9001):
    f, l = random.choice(first), random.choice(last)
    dob = datetime(1950, 1, 1) + timedelta(days=random.randint(0, 365 * 55))
    tier = random.choices(["None", "Silver", "Gold", "Platinum"], [70, 18, 9, 3])[0]
    passengers.append([f, l, f"{f.lower()}.{l.lower()}{i}@example.com", dob.strftime("%Y-%m-%d"), tier])
ins("passengers", ["first_name", "last_name", "email", "date_of_birth", "loyalty_tier"], passengers)

# Bookings and tickets, respecting aircraft capacity
seats_taken = {}
def seat_for(fid, cabin):
    ac = aircraft[flights[fid - 1][2] - 1]
    cap = ac[3] if cabin == "Business" else ac[2]
    rows = range(1, ac[3] // 4 + 1) if cabin == "Business" else range(ac[3] // 4 + 1, ac[3] // 4 + 1 + cap // 6)
    letters = "ACDF" if cabin == "Business" else "ABCDEF"
    free = [f"{r}{c}" for r in rows for c in letters if f"{r}{c}" not in seats_taken.setdefault(fid, set())]
    if not free: return None
    s = random.choice(free); seats_taken[fid].add(s); return s

bookings, tickets, payments, used_refs = [], [], [], set()
alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
# Frequent flyers book more often: weight passengers by loyalty tier
weights = [{"None": 1, "Silver": 3, "Gold": 6, "Platinum": 10}[p[4]] for p in passengers]
bid = 0
for fid, fl in enumerate(flights, start=1):
    ac = aircraft[fl[2] - 1]
    dep = datetime.strptime(fl[3], "%Y-%m-%d %H:%M:%S")
    peak = 1.12 if dep.weekday() in (4, 6) or dep.day >= 19 else 1.0    # Fridays, Sundays and pre-Christmas are busier
    eco_lf = min(0.99, random.betavariate(7, 2.5) * peak)
    bus_lf = min(1.0, random.betavariate(4, 3) * peak)
    demand = [("Economy", int(ac[2] * eco_lf)), ("Business", int(ac[3] * bus_lf))]
    for cabin, n in demand:
        for _ in range(n):
            seat = seat_for(fid, cabin)
            if seat is None: break
            booked = dep - timedelta(days=int(random.expovariate(1 / 30)) + 1, hours=random.randint(0, 23))
            days_out = (dep - booked).days
            price = float(fl[5]) * (2.8 if cabin == "Business" else 1) * (1.45 if days_out < 7 else 1.15 if days_out < 21 else 1.0) * peak
            status = "Cancelled" if (fl[6] == "Cancelled" or random.random() < 0.03) else "Confirmed"
            while True:
                ref = "".join(random.choice(alphabet) for _ in range(6))
                if ref not in used_refs: used_refs.add(ref); break
            bid += 1
            pid = random.choices(range(1, len(passengers) + 1), weights)[0]
            bookings.append([ref, pid, booked.strftime("%Y-%m-%d %H:%M:%S"), status])
            tickets.append([bid, fid, seat, cabin, round(price, 2), 0 if status == "Cancelled" else 1])
            payments.append([bid, round(price, 2), random.choices(["Card", "PayPal", "Voucher"], [80, 15, 5])[0], booked.strftime("%Y-%m-%d %H:%M:%S")])
ins("bookings", ["booking_ref", "passenger_id", "booked_at", "status"], bookings)
ins("tickets", ["booking_id", "flight_id", "seat_number", "cabin_class", "price_paid", "is_active"], tickets)
ins("payments", ["booking_id", "amount", "method", "paid_at"], payments)

with open("sql/02_seed_data.sql", "w") as f:
    f.write("-- Generated by generate_seed_data.py (fictional sample data)\nUSE airline_reservation;\n\n" + "\n\n".join(out) + "\n")
print(f"{len(flights)} flights, {len(passengers)} passengers, {len(bookings)} bookings")
