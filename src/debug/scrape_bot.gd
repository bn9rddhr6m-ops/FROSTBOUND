class_name ScrapeBot
extends Node
## Test bot: once the windshield has iced up, climb out of the rear hatch,
## walk along the left track to the cab's step, scrape the glass clear and
## climb back in.

enum Step { WAIT_FROST, TO_HATCH, WAIT_EXIT, ALONG_TRACK, TO_STEP, SCRAPE, BACK_ALONG, TO_HATCH_OUTSIDE, WAIT_ENTRY, DONE }

const REACH: float = 0.9
## Walk this far left of the centre line to clear the tracks, model x.
const SIDE_X: float = -3.4
## Start scraping once the glass is at least this frosted.
const START_AT: float = 0.5
const DONE_BELOW: float = 0.05

var player: Player
var _step: Step = Step.WAIT_FROST
var _time: float = 0.0
var _pending: bool = false


func _physics_process(delta: float) -> void:
	if player == null or _step == Step.DONE:
		return
	_time += delta
	var crawler: Crawler = player.crawler
	var systems: VehicleSystems = crawler.systems
	var hull: Vector3 = crawler.config.hull_size
	var hatch_out: Vector3 = CrawlerLayout.hatch_outside_point(hull)
	var side_rear: Vector3 = Vector3(SIDE_X, hatch_out.y, hatch_out.z)
	var step_point: Vector3 = CrawlerLayout.windshield_scrape_points()[0]
	match _step:
		Step.WAIT_FROST:
			if systems.windshield_frost >= START_AT:
				print("[scrape-bot] glass iced %d%%, going out" % roundi(systems.windshield_frost * 100.0))
				_step = Step.TO_HATCH
		Step.TO_HATCH:
			if _walk_to(crawler.local_to_interior(CrawlerLayout.hatch_inside_point(hull))):
				player.request_hatch()
				_step = Step.WAIT_EXIT
		Step.WAIT_EXIT:
			if player.outside:
				_step = Step.ALONG_TRACK
			elif not player.is_hatch_pending() and fmod(_time, 1.0) < delta:
				player.request_hatch()
		Step.ALONG_TRACK:
			if _walk_to(crawler.local_to_world(side_rear)):
				_step = Step.TO_STEP
		Step.TO_STEP:
			if _walk_to(crawler.local_to_world(step_point)):
				player.bot_scrape = true
				_step = Step.SCRAPE
		Step.SCRAPE:
			_walk_to(crawler.local_to_world(step_point))
			if systems.windshield_frost <= DONE_BELOW:
				player.bot_scrape = false
				print("[scrape-bot] glass clear after %.0f s" % _time)
				_step = Step.BACK_ALONG
		Step.BACK_ALONG:
			if _walk_to(crawler.local_to_world(side_rear)):
				_step = Step.TO_HATCH_OUTSIDE
		Step.TO_HATCH_OUTSIDE:
			if _walk_to(crawler.local_to_world(hatch_out)):
				player.request_hatch()
				_step = Step.WAIT_ENTRY
		Step.WAIT_ENTRY:
			if not player.outside:
				print("[scrape-bot] back inside")
				player.bot_walk_active = false
				_step = Step.DONE
			elif not player.is_hatch_pending() and fmod(_time, 1.0) < delta:
				player.request_hatch()


func _walk_to(point: Vector3) -> bool:
	player.bot_walk_target = point
	var flat := point - player.global_position
	flat.y = 0.0
	player.bot_walk_active = flat.length() > REACH
	return not player.bot_walk_active
