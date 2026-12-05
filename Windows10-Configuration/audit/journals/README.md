# Clean PC deployment journals

These are sanitized exports from the three live Setup runs on the clean PC. Each entry identifies the setting, the change order, and the previous and requested states. It preserves portable scalar values and records when a value was omitted.

| Run | Journal entries |
| --- | ---: |
| [Original default run](clean-reference-default.json) | 279 |
| [Expanded default run](clean-reference-expanded.json) | 267 |
| [Final default run](clean-reference-final.json) | 47 |

The exports are audit evidence. Rollback uses the original journal on the test PC, including its machine and profile bindings. The original journals retain the exact values, device information, and target paths used for recovery. See the [baseline comparison](../../BASELINE-COMPARISON.md) for the corresponding Setup results and post-restart verification.
