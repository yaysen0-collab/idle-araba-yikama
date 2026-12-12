class_name Reputation
## İşletme itibarı: the average satisfaction of the last completed orders.
## Window, thresholds and customer waits live in config/wash_config.tres ("İtibar" group).
## The scores themselves are saved by Save (section "reputation").


## Average of the last `window` scores (all of them when there are fewer). -1 when there is no review yet.
static func average(scores: Array, window: int) -> float:
	if scores.is_empty():
		return -1.0
	var n := mini(maxi(window, 1), scores.size())
	var sum := 0.0
	for i in range(scores.size() - n, scores.size()):
		sum += float(scores[i])
	return sum / n


## The range the next customer's wait is drawn from. With no review yet the normal range is used.
static func gap_range(rep: float, cfg: WashConfig) -> Vector2:
	if rep < 0.0:
		return cfg.customer_gap_seconds
	if rep >= cfg.reputation_high_threshold:
		return cfg.customer_gap_high_reputation
	if rep < cfg.reputation_low_threshold:
		return cfg.customer_gap_low_reputation
	return cfg.customer_gap_seconds


static func band(rep: float, cfg: WashConfig) -> String:
	if rep < 0.0:
		return "yok"
	if rep >= cfg.reputation_high_threshold:
		return "yüksek"
	if rep < cfg.reputation_low_threshold:
		return "düşük"
	return "orta"


## "82" or "81,7" (Turkish decimal comma).
static func text(rep: float) -> String:
	if absf(rep - roundf(rep)) < 0.05:
		return str(int(roundf(rep)))
	return ("%.1f" % rep).replace(".", ",")
