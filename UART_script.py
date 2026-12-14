import serial
from datetime import datetime

ser = serial.Serial(
    port="COM5",
    baudrate=115200,
    timeout=75
)

print("Waiting for FPGA results...")

while True:

    line = ser.readline().decode(
        "ascii", errors="ignore"
    ).strip()

    if not line:
        continue

    values = line.split(",")

    if len(values) != 6:
        print("Unexpected data:", line)
        continue

    try:

        mean, variance, crest2, msd, kurtosis = [
            int(value, 16) / 256
            for value in values[:5]
        ]

        fault_type = int(values[5], 16)

        print("\n" + "-" * 40)
        print(datetime.now().strftime("%H:%M:%S"))
        print(f"Mean:       {mean:.4f}")
        print(f"Variance:   {variance:.4f}")
        print(f"Crest2:     {crest2:.4f}")
        print(f"MSD:        {msd:.4f}")
        print(f"Kurtosis:   {kurtosis:.4f}")
        print(f"Fault type: {fault_type}")

    except ValueError:
        print("Invalid data:", line)