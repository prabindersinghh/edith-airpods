# Evaluation

The scripts behind the benchmark results in the [README](../README.md#models-and-benchmarks).
The EDITH model weights are not included; the scripts score any compatible model.

## Google Mobile Actions

[`mobile_actions_eval.py`](mobile_actions_eval.py) scores a model on the 961-item evaluation
split of Google's Mobile Actions dataset with Google's exact-match scoring, unchanged.

```sh
pip install torch transformers huggingface_hub
python mobile_actions_eval.py --model <path-or-hub-id> --name my-model
python mobile_actions_eval.py --model Qwen/Qwen3-0.6B --qwen --name qwen3-0.6b
```

Use `--qwen` for models that use Qwen's chat format; FunctionGemma-format models need no flag.
A GPU is recommended.

## EarBench-Voice

[`earbench_voice.py`](earbench_voice.py) builds and scores EarBench-Voice: spoken assistant
commands, transcribed by an ASR model, scored as function calls.

- **Audio:** the close-talk headset recordings from the SLURP test split
  (Bastianelli et al., EMNLP 2020), 1,548 recordings.
- **Task:** 22 SLURP intents that an earbud assistant performs become 22 tools; each intent's
  entity types become that tool's arguments.
- **Metrics:** *function* (the right tool) and *command* (the right tool with every gold slot
  filled correctly, token F1 of at least 0.5), on ASR text and on the gold transcript.

The script runs on [Modal](https://modal.com):

```sh
pip install modal
modal deploy earbench_voice.py
# then, from Python: fetch.remote() once, and bench.remote([...model directories])
```

### Data licences

SLURP labels are licensed under CC BY 4.0 and the audio under CC BY-NC 4.0. The script downloads
both from their original sources ([labels](https://github.com/pswietojanski/slurp),
[audio](https://zenodo.org/record/4274930)); no SLURP data is redistributed in this repository.

## BFCL

Berkeley Function Calling Leaderboard results were produced with the official
[`bfcl-eval`](https://github.com/ShishirPatil/gorilla/tree/main/berkeley-function-call-leaderboard)
package. The reported number is the unweighted mean of the 13 non-live and live single-turn
categories, run on the same harness for every model.
