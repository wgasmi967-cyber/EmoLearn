fer[0] → happy     (current frame aggregation)
fer[1] → neutral
fer[2] → confused

Dominant FER = argmax(fer)
```

**FER confirmation rule stays:**
```
FER confused confirmed   if Δconfused ↑ OR Δfrustrated ↑
FER happy confirmed      if Δconcentrated ↑ OR Δbored ↓
FER neutral              always passes, no override
```

---

## ⚡ EMERGENCY OVERRIDES

| KS State | LSTM Variation | Action |
|---|---|---|
| `q_completed >= 1.0` | any | `end_session` |
| `q_completed > 0.85` + `recent_acc < 0.3` | any | `end_session` |
| `hint_rate > 0.7` + `mastery < 0.3` | `Δfrustrated ↑` | `end_session` |
| `hint_rate > 0.7` + `mastery < 0.3` | `Δconfused ↑` | `easier` + `trigger_hint` + `with_explanation` |
| `recent_acc < 0.3` + `q_completed > 0.3` | `Δfrustrated ↑` | `end_session` |
| `recent_acc < 0.3` + `q_completed > 0.3` | `Δconfused ↑` | `easier` + `give_encouragement` |
| `q_completed > 0.85` + `mastery > 0.5` | any | `give_encouragement` + `end_session` |

---

## 🔴 ZONE 1 — mastery < 0.3

### KS Base

| recent_acc | hint_rate | Base |
|---|---|---|
| > 0.6 | any | `same` — student recovering |
| < 0.6 | > 0.5 | `easier` + `trigger_hint` + `with_explanation` |
| < 0.6 | < 0.5 | `easier` + `give_encouragement` |

### LSTM Variation Modifier

| Variation | Effect |
|---|---|
| `Δconcentrated ↑` | override easier → `same` + `give_encouragement` |
| `Δbored ↑` | keep easier + `change_type → fill_blank` |
| `Δconfused ↑` | force `trigger_hint` + `with_explanation` regardless of hint_rate |
| `Δfrustrated ↑` | force `easier` + `give_encouragement`, block end_session |
| `Δfrustrated ↓` + `Δconcentrated ↑` | student recovering → `same` + `give_encouragement` |

### FER Modifier (current values, confirmed by LSTM variation)

| FER Dominant | Confirmation | Effect |
|---|---|---|
| `confused` | `Δconfused ↑` OR `Δfrustrated ↑` | `with_explanation` + `trigger_hint` |
| `happy` | `Δconcentrated ↑` OR `Δbored ↓` | `give_encouragement` + soften difficulty drop |
| `neutral` | always | no change |
| `confused` | NOT confirmed | FER dismissed |

**Type rules:**
```
default                  → radio or fill_blank
Δbored ↑                 → fill_blank (more active)
prompt                   → BLOCKED in zone 1
with_explanation         → True whenever hint triggered
```

---

## 🟡 ZONE 2 — 0.3 ≤ mastery ≤ 0.7

### KS Base

| recent_acc | hint_rate | Base |
|---|---|---|
| > 0.7 | < 0.4 | `harder` |
| > 0.7 | > 0.4 | `same` + `trigger_hint` (wean off) |
| 0.4 → 0.7 | any | `same` + adjust type |
| < 0.4 | any | `easier` |

### LSTM Variation Modifier

| Variation | Effect |
|---|---|
| `Δconcentrated ↑` | override same → `harder`, unlock `prompt` if q_completed > 0.6 |
| `Δbored ↑` | push `harder` + `change_type → multiple_choice` regardless of recent_acc |
| `Δconfused ↑` | add `trigger_hint` + `with_explanation`, override harder → `same` |
| `Δfrustrated ↑` | override harder → `easier` + `give_encouragement` + `with_explanation` |
| `Δfrustrated ↓` + `Δconcentrated ↑` | recovering → push `harder` + `give_encouragement` |
| `Δbored ↑` + `Δconfused ↑` | conflicting → stay `same` + `change_type → multiple_choice` |

### FER Modifier (current values, confirmed by LSTM variation)

| FER Dominant | Confirmation | Effect |
|---|---|---|
| `confused` | `Δconfused ↑` OR `Δfrustrated ↑` | force `with_explanation` + `trigger_hint` |
| `happy` | `Δconcentrated ↑` OR `Δbored ↓` | unlock `prompt` + push `harder` |
| `neutral` | always | no change |

**Type rules:**
```
q_completed > 0.6 + Δconcentrated ↑    → prompt
Δbored ↑                                → multiple_choice
Δconfused ↑ OR Δfrustrated ↑           → fill_blank or radio
default                                 → multiple_choice
```

---

## 🟢 ZONE 3 — mastery > 0.7

### KS Base

| recent_acc | hint_rate | Base |
|---|---|---|
| > 0.8 | < 0.3 | `harder` + `prompt` |
| > 0.8 | > 0.3 | `same` + discourage hints |
| 0.5 → 0.8 | any | `same` + `multiple_choice` |
| < 0.5 | any | `medium` — mastery inflated |

### LSTM Variation Modifier

| Variation | Effect |
|---|---|
| `Δconcentrated ↑` | `give_encouragement` + keep `harder` + `prompt` |
| `Δbored ↑` | push `prompt` + `harder` (needs more stimulation) |
| `Δconfused ↑` | demote to zone 2 behavior + `with_explanation` |
| `Δfrustrated ↑` | drop to `same` + `give_encouragement` + `multiple_choice` |
| `Δfrustrated ↓` + `Δconcentrated ↑` | back on track → restore `harder` + `prompt` |
| `Δbored ↑` + `Δfrustrated ↑` | conflicting → `same` + `change_type → prompt` |

### FER Modifier (current values, confirmed by LSTM variation)

| FER Dominant | Confirmation | Effect |
|---|---|---|
| `confused` | `Δconfused ↑` OR `Δfrustrated ↑` | zone 2 demotion + `with_explanation` |
| `happy` | `Δconcentrated ↑` OR `Δbored ↓` | `give_encouragement` + push `prompt` + `harder` |
| `neutral` | always | no change |

**Type rules:**
```
default                                  → prompt
Δfrustrated ↑ OR Δconfused ↑ confirmed  → multiple_choice
Δbored ↑                                 → prompt (more demanding)
recent_acc declining                     → multiple_choice
```

---

## Execution Order
```
1. compute_lstm_deltas(lstm_now, lstm_prev)
         ↓
2. check_emergency_overrides(ks, lstm_deltas)
         ↓
3. classify_zone(mastery)
         ↓
4. apply_ks_base_rules(ks)
         ↓
5. apply_lstm_variation_modifiers(deltas, decision)
         ↓
6. if camera_granted:
       dominant_fer = argmax(fer)
       if fer_confirmed(dominant_fer, deltas):
           apply_fer_modifiers(dominant_fer, decision)
         ↓
7. return action_bundle

#output shcema 
{
  "difficulty": "easy" | "medium" | "hard" | "same",
  "question_type": "radio" | "fill_blank" | "multiple_choice" | "prompt",
  "trigger_hint": True | False,
  "give_encouragement": True | False,
  "end_session": True | False,
  "with_explanation": True | False,
  "camera_used": True | False
}