import pandas as pd
import matplotlib.pyplot as plt

df: list[pd.DataFrame] = []

read_file = ["Streaming", "Web Browsing", "VoIP - Discord", "VoIP - Microsoft Teams"]
to_read = ["../data/streaming_dataset.csv", "../data/net_browsing.csv", "../data/discord_VoIP.csv", "../data/teams_VoIP.csv"]

K:int = len(read_file)

my_ap = ["30:67:a1:e5:5e:58", "3c:78:95:09:3a:68"]
my_device = ["ae:df:17:1c:24:c0", "52:38:10:f0:c0:b3", "8e:79:82:eb:04:6c"]

cols = ["wlan.ta", "wlan.ra", "wlan.sa", "wlan.da", "wlan.bssid"]

for path in to_read:
    cur_df = pd.read_csv(path, index_col=False, sep=";", low_memory=False)

    mac_cols = cur_df[cols].astype(str).apply(lambda c: c.str.lower().str.strip())
    wanted = [*my_ap, *my_device]

    mask = mac_cols.isin(wanted).any(axis=1)

    filtered = cur_df[mask]
    df.append(filtered)

    print(100.0 * filtered.shape[0] / cur_df.shape[0])

print(df[0].dtypes)

# calcualte % of AP->Device and Device->AP
fig, ax = plt.subplots(K, figsize=(7, 5*K))

fig.suptitle("Traffic dominance data only", fontsize=16)

for ind, cur_df in enumerate(df):
  type_names = [
      "Non-DS / Mgmt",
      "Device → AP",
      "AP → Device",
      "Device ↔ Device"
  ]
  types = [[False, False], [False, True], [True, False], [True, True]]

  cur_df = cur_df[cur_df["wlan.fc.type"] == 2.0]
  saved_values = []
  for ind_2, selected_type in enumerate(types):
    sel_df = cur_df[(cur_df["wlan.fc.fromds"] == selected_type[0]) & (cur_df["wlan.fc.tods"] == selected_type[1])]

    cnt: int = sel_df.shape[0]

    saved_values.append(cnt)
  
  wedges, texts, autotexts = ax[ind].pie(
        saved_values,
        autopct=lambda p: f"{p:.1f}%" if p > 2 else "",
        startangle=90
    )

  ax[ind].set_title(read_file[ind])

  print(saved_values)
  ax[ind].legend(
      wedges,
      type_names,
      loc="center left",
      bbox_to_anchor=(1, 0.5)
  )
plt.tight_layout()
plt.show()

fig, ax = plt.subplots(K, figsize=(7, 4*K))

# Display statistics of frames 
# display the types

for ind, cur_df in enumerate(df):
  types_mapped = {0.0:"Management", 1.0:"Control", 2.0:"Data", 3.0:"Extension"}

  types = cur_df["wlan.fc.type"].map(types_mapped).fillna("Unknown").value_counts(normalize=True)

  ax[ind].set_title(read_file[ind])

  ax[ind].bar(types.index, types.values)

plt.show()
# Information on QoS parameters

qos_fields = ["wlan.qos.tid", "wlan.qos.eosp", "wlan.qos.ack" , "wlan.qos.amsdupresent", "wlan.qos.queue_size", "wlan.qos.txop_dur_req"]
qos_field_names = { qos_fields[0] : {
  0.0 : "Best Effort - 0",
  1.0 : "Background - 1",
  2.0 : "Background - 2",
  3.0 : "Best Effort - 3",
  4.0 : "Video - 4",
  5.0 : "Video - 5",
  6.0 : "Voice - 6",
  7.0 : "Voice (Highest) - 7",
}, qos_fields[2] : {
    "0x0000" : "Normal Ack",
    "0x0001" : "No Ack",
    "0x0002" : "No Explicit ACK",
    "0x0003" : "Block Ack",
  }
}
# display priorities
for i in qos_fields:
  fig, ax = plt.subplots(K, figsize=(7, 4*K))

  plt.subplots_adjust(hspace=0.6) 
  for ind, cur_df in enumerate(df):
    cur_df[i] = cur_df[i].dropna()

    if i == qos_fields[0]:
      cur_df = cur_df[cur_df[i] <= 7]

    qos_df = cur_df[i].map(lambda x: qos_field_names[i][x] if (i in qos_field_names) and (x in qos_field_names[i]) else x)

    ax[ind].set_title(read_file[ind])

    if i == "wlan.qos.queue_size":
      qos_df = qos_df.astype(float)
      qos_df.plot.box(ax=ax[ind])
      ax[ind].set_ylabel("QoS queue size")
    else:
      qos_df = qos_df.value_counts(normalize=True)
      ax[ind].bar(qos_df.index.astype(str), qos_df.values)

      ax[ind].tick_params(axis='x', labelrotation=45)

plt.show()

# box plots
box_plot_graphs = ["radiotap.dbm_antsignal"]

fig, ax = plt.subplots(K, figsize=(7, 4*K))

for ind, cur_df in enumerate(df):
  for i in box_plot_graphs:
    cur_df[i].map(lambda x: x.split(",")[0]).astype(float).plot.box(ax=ax[ind])

    ax[ind].set_ylabel("Signal Strength (dBm)")

plt.show()
