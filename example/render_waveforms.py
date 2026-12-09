"""Render the seed-17 paired-request samples from the Verilator log as SVG."""
from pathlib import Path
import re
import sys

source = Path(sys.argv[1] if len(sys.argv) > 1 else "build/bursts-17.log")
dest = Path("docs/waveforms")
dest.mkdir(parents=True, exist_ok=True)
samples = []
for line in source.read_text().splitlines():
    match = re.search(r"PAIR (\d+) (\w{3}) (\w{2}) (\w{3}) (\w{3}) (\w{3})$", line)
    if match:
        cycle, *signals = match.groups()
        samples.append((int(cycle), dict(zip(["AW", "W", "B", "AR", "R"], signals))))


def render(request, response, title, filename):
    def handshakes(channel):
        return [(i, pins[channel][2]) for i, (_, pins) in enumerate(samples)
                if pins[channel].startswith("11")]

    starts = handshakes(request)
    ends = handshakes(response)
    if [i for _, i in starts] != list("3933") or [i for _, i in ends] != list("9333"):
        raise ValueError(f"Unexpected {request}/{response} ordering or incomplete samples")
    first = starts[0][0]
    last = ends[1][0]
    rows = samples[first:last+1]
    if starts[1][0] >= ends[0][0] or rows[-1][0] - rows[0][0] != len(rows)-1:
        raise ValueError("Expected overlapping requests and contiguous samples")

    channels = [request, response] if request == "AR" else ["AW", "W", "B"]
    lanes = [(ch, idx) for ch in channels for idx in (0, 1)]
    width = 1100
    pitch = 910 / len(rows)
    left = 155
    bottom = 114 + 34*len(lanes)
    svg = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width} {bottom+142}" width="{width}" height="{bottom+142}">',
           f'<title>{title}</title>', '<rect width="100%" height="100%" fill="#f7fafc"/>',
           '<g font-family="sans-serif" fill="#142d46">']

    def label(x, y, value, size=15, anchor="start", color="#142d46"):
        svg.append(f'<text x="{x:.1f}" y="{y}" fill="{color}" font-size="{size}" text-anchor="{anchor}">{value}</text>')

    label(20, 31, title, 23)
    label(20, 57, f"Seed 17  /  rising edges  /  cycle 0 corresponds to simulation sample {rows[0][0]}")
    label(20, 90, "Relative cycle")
    depth = 0
    for i, (_, pins) in enumerate(rows):
        x = left + i*pitch
        depth += int(pins[request].startswith("11")) - int(pins[response].startswith("11"))
        if depth == 2:
            svg.append(f'<rect x="{x}" y="100" width="{pitch}" height="{bottom-62}" fill="#d9f4ef"/>')
        svg.append(f'<path d="M{x} 100 V{bottom+37}" stroke="#cedae3"/>')
        label(x+pitch/2, 90, i, 14, "middle")
        label(x+pitch/2, bottom+26, depth, 16, "middle")
    label(20, bottom+26, "Depth after edge")
    for row, (ch, idx) in enumerate(lanes):
        y = 111 + row*34
        color = "#81419c" if ch == response else "#075d87"
        label(20, y+14, ch + ("READY" if idx else "VALID"), 15, color=color)
        path = []
        for i, (_, pins) in enumerate(rows):
            level = y if pins[ch][idx] == "1" else y+17
            path.append((f"M{left} {level}" if not i else f"V{level}") + f"H{left+(i+1)*pitch}")
        svg.append(f'<path d="{" ".join(path)}" fill="none" stroke="{color}" stroke-width="2.4"/>')
    for row, (channel, events) in enumerate([(request, starts), (response, ends)]):
        summary = "     /     ".join(f"cycle {i-first}   ID {ident}" for i, ident in events[:2])
        label(20, bottom+64+row*25, f"{channel} accepted", 16)
        label(left, bottom+64+row*25, summary, 16)
    label(20, bottom+121, "Green shows two requests outstanding. ID 9 completes before the older ID 3.", 16, color="#00685f")
    svg.append("</g></svg>")
    (dest / filename).write_text("\n".join(svg) + "\n")


render("AW", "B", "Outstanding writes and reversed B responses", "writes.svg")
render("AR", "R", "Outstanding reads and reversed R responses", "reads.svg")
