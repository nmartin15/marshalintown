# A hospital bill, two ways

This is the path Marshal is built around. Left is what a patient does with a paper summary, a phone tree, and a drawer. Right is the same bill on one case. The mail clocks belong to the hospital and the plan. Marshal shortens the work between those clocks.

The interactive version of this page, with the bubbles and arrows, is the canvas `hospital-bill-flow`. This file is the copy that lives in the repository.

## Your time

These bars are hours you spend, not days you wait.

| Path | Your time | What you are holding |
| --- | --- | --- |
| Without Marshal | About 8–12 hours, if you do not quit | The whole story, for 1–6 months |
| With Marshal | About 2 hours | The phone holds the pages, the letters, and the dates |

The 7–30 days a hospital often takes to mail an itemized list are not in those hours. Both paths wait.

## The steps

Read across a row. The middle column is the time you get back.

### 1. The summary arrives

| | Without Marshal | With Marshal |
| --- | --- | --- |
| Time | 30 minutes | 15 minutes |
| What it looks like | One or two pages. A total, an amount due, and a phone number. No procedure codes. | Photograph each page. A few minutes a page. The pages stay on the phone and open one case. |
| The cost | The big number feels like the bill. You still do not know what to ask. | The total and the amount due are both kept. The next screen is the letter. |

Saved: half the time, and a case exists.

### 2. The first ask

| | Without Marshal | With Marshal |
| --- | --- | --- |
| Time | 30–90 minutes | 15 minutes |
| What it looks like | You call. You wait on hold. You hear a payment plan. The request for every code is usually never written down. | You review a letter that asks for the date, the procedure code, the units, and the amount on every line. A Washington hospital can also get the charity-care letter in the same sitting. |
| The cost | You hang up with no list, and no copy of what you said. | Mark it sent and those words freeze. Income stays out of the charity letter. |

Saved: the hold.

### Both sides wait: 7–30 days

The hospital mails the itemized list. Marshal does not shorten this. If you are self-pay and you have a written estimate, day 120 of the federal good faith estimate window (45 CFR 149.620) is also running. Marshal computes that date when the facts are on the case.

### 3. The itemized stack

| | Without Marshal | With Marshal |
| --- | --- | --- |
| Time | An evening, or never | About 1 hour |
| What it looks like | Many pages. Revenue codes, tight money columns, and often no CPT code. The facility bill and the physician bill may be two documents. | The new pages go on the same bill. Each amount keeps the printed text and the spot on the page. A shaky digit is held out. The hour covers a repeated line, a bad total, a missing code, and a public rate used only as a question. |
| The cost | The columns blur. A digit from the next column is easy to grab. Most people stop here. | You are checking the page, not retyping the bill. |

Saved: the evening.

### 4. The letter that names a line

| | Without Marshal | With Marshal |
| --- | --- | --- |
| Time | 1–2 hours, or never | About 20 minutes |
| What it looks like | If you write at all, it says “please review my bill.” A later phone call tells a different story. | The letter names the line, the code, the date, and the amount, and asks the office to explain or remove that charge. A call card says the same thing. |
| The cost | Nothing points at a code, a date, and an amount. Next time, you start over. | A repeated charge can name the extra dollars. A gap against a public rate stays a question. |

Saved: a letter that often never gets written, finished the day the pages are in hand.

### Both sides wait: weeks to months

Replies, the plan’s form, and more statements. The calendar is the same. The work when each envelope arrives is not.

### 5. Every later envelope

| | Without Marshal | With Marshal |
| --- | --- | --- |
| Time | About 1 hour, each time | About 15 minutes |
| What it looks like | A reply, an explanation of benefits, another statement. They land in a drawer, not on the first bill. | The reply is photographed onto the same case. The checks run again. An appeal appears only when a denial and its deadline are actually there. |
| The cost | You rebuild the story from memory. This goes on for months. | The sent letter stays frozen. Day 120 on a self-pay estimate is still on the case. |

## What the phone does in this build

The iOS app photographs each page onto a local case, reads printed text on-device with Apple Vision, groups charge lines, and asks you to confirm shaky numbers before the checks run. The sample bill and a photo bill both draft the itemized request, the Washington charity-care request, and—when a line supports it—the letter that names a charge, plus the call card.

A later envelope (itemized list, explanation of benefits, statement, denial, or other reply) photographs onto the same case. The checks run again. You can add coverage, visit, good faith estimate, and denial facts so federal screens and next steps update. Next steps include letters that are ready and steps whose letter still needs facts. When an explanation of benefits is on the case, bill lines can be matched to EOB lines (same code and date first). The archive can be exported or imported as a JSON bundle, optionally sealed with a passphrase. Cloud layout OCR is optional and off by default; when configured, each page records a disclosure before it is sent.

Ranges are a typical US hospital statement, not a statute. Do not put a real bill in this repository.
