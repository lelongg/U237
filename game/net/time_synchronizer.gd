extends _NetworkTimeSynchronizer

var dropped_samples := 0
var _test_idx := -1


func _ready() -> void:
	add_to_group("dumpable")


func _is_sample_usable(sample: NetworkClockSample) -> bool:
	var usable := (
		sample.get_rtt() > 0.0
		and is_finite(sample.get_offset())
		and super._is_sample_usable(sample)
	)
	if not usable:
		dropped_samples += 1
	return usable


func simulate_pong(rtt: float, offset: float) -> void:
	if _sample_buffer == null:
		_sample_buffer = _RingBuffer.new(sync_samples)
	var idx := _test_idx
	_test_idx -= 1
	var sample := NetworkClockSample.new()
	sample.ping_sent = get_time() - rtt
	_awaiting_samples[idx] = sample
	var remote := get_time() - rtt / 2.0 + offset
	_handle_pong(1, var_to_bytes([idx, remote, remote]))


func dump_state() -> Dictionary:
	return {
		"time_finite": is_finite(get_time()),
		"offset": remote_offset,
		"dropped_samples": dropped_samples,
	}
