## Frame luminance statistics, in one place, so the capture tools and the readability guard cannot
## disagree about what "readable" means.
##
## Luminance is Rec.709 luma on the display-encoded (sRGB) frame, which is what a reviewer sees.
## `clipped` deliberately means *white*: a saturated signal colour (acid #C8FF1E) has a channel at
## maximum by definition and is not a blown frame, while a practical that has burned to white has all
## three channels at maximum.
##
## docs/style-guide.md §3.5 is the table these numbers are read against: night frames run a mean of
## 0.10–0.22 with a peak of 0.80–0.99 and a darkest-2% at or under 0.03.
class_name FrameStats
extends RefCounted

const BLACK_FLOOR := 0.020
const WHITE := 0.98


static func measure(image: Image) -> Dictionary:
	var data := image.get_data()
	var bpp := data.size() / maxi(image.get_width() * image.get_height(), 1)
	var total := 0
	var sum := 0.0
	var white := 0
	var below := 0
	var hist := PackedInt32Array()
	hist.resize(256)
	hist.fill(0)
	for i in range(0, data.size(), bpp):
		var r := data[i]
		var g := data[i + 1]
		var b := data[i + 2]
		var luma := int(round(0.2126 * float(r) + 0.7152 * float(g) + 0.0722 * float(b)))
		luma = clampi(luma, 0, 255)
		hist[luma] += 1
		sum += float(luma) / 255.0
		total += 1
		if mini(r, mini(g, b)) >= int(WHITE * 255.0):
			white += 1
		if float(luma) / 255.0 < BLACK_FLOOR:
			below += 1
	var result := {
		"width": image.get_width(), "height": image.get_height(),
		"mean": sum / float(maxi(total, 1)),
		"clipped": float(white) / float(maxi(total, 1)),
		"below_floor": float(below) / float(maxi(total, 1)),
	}
	for pair in [["p1", 0.01], ["p50", 0.5], ["p95", 0.95], ["p99", 0.99], ["peak", 0.9995]]:
		result[pair[0]] = _percentile(hist, total, float(pair[1]))
	result["shadow_floor"] = _shadow_mean(hist, total)
	return result


static func _percentile(hist: PackedInt32Array, total: int, q: float) -> float:
	var want := int(float(total) * q)
	var seen := 0
	for bin in 256:
		seen += hist[bin]
		if seen >= want:
			return float(bin) / 255.0
	return 1.0


## Mean luminance of the darkest 2% of the frame: the shadow the grade actually delivers, which is what
## "lifted blacks" looks like as a number.
static func _shadow_mean(hist: PackedInt32Array, total: int) -> float:
	var want := maxi(int(float(total) * 0.02), 1)
	var seen := 0
	var sum := 0.0
	for bin in 256:
		var take := mini(hist[bin], want - seen)
		sum += float(take) * float(bin) / 255.0
		seen += take
		if seen >= want:
			break
	return sum / float(want)
