---
name: usability-review
description: Reviews an app screen, web page, dialog or user flow for usability with the Nielsen Norman Group's ten usability heuristics, and reports what would stop, slow or mislead a real person, with a fix for each. Use it whenever a user interface is designed, built, changed or reviewed, before calling the work finished, even if nobody says "usability"; also when the user mentions Nielsen, Norman, NN/g, nngroup.com, heuristics, UX, "confusing", "hard to find", "nobody noticed the button" or "is this easy to use?". It goes with a platform's design guidelines (Apple's HIG, Material), which it doesn't replace. Not for code with no interface.
---

# Usability review

Platform guidelines say whether a control is the right one, drawn the right way. They rarely say whether a person will
find it, understand it or recover from a mistake with it. This review asks that. A screen can follow every platform
rule and still hide the one setting someone came for.

The method is the Nielsen Norman Group's heuristic evaluation. Sources, worth opening when a point is contested:

- Heuristics: https://www.nngroup.com/articles/ten-usability-heuristics/
- Method: https://www.nngroup.com/articles/how-to-conduct-a-heuristic-evaluation/
- Any control or pattern: search nngroup.com for it (sliders, for example:
  https://www.nngroup.com/articles/gui-slider-controls/)

If a page can't be read, go on with the checklist below and say so. Don't attribute to NN/g something you haven't read
there or here.

## When

- **Before building:** run the checklist over the design. Changing a plan is cheaper than changing a screen.
- **Before finishing:** run it over the real screen, from screenshots or the running app. Code alone doesn't show what
  is off screen, cut off or lost among other things. If you could only read code, say so in the report.

## How

1. **Set the scope.** Name the person, what they came to do, in their words, and the device. "Someone wants fewer carbs
   this month, on an iPhone" finds more than "review the settings screen". Take one task at a time.
2. **Walk the whole task once without judging**, starting where the person would really start (the app's first screen,
   not the screen you built) and ending when they can tell it worked. Write down each step and what they must know to
   take it. Problems of finding things live before the new screen, and problems of trust live after Save.
3. **Work the real values through.** Take the values the person would start with and follow what each control does to
   them, there and back again: does undoing a change give back what they had? What else moved, and was it said? This
   finds harm that no screenshot shows, and it can be done from code.
4. **Try to break it:** wrong input, leaving halfway, nothing there yet, very long content, large text, offline, and
   changing their mind after saving, including what other screens still say then.
5. **Judge each finding.** Breaking a heuristic isn't always a problem; the setting matters. Drop what wouldn't bother
   a real person, and check the rest against the code or the screen so that none is a guess. Then go down the ten
   heuristics once, as a check for what the walk missed.
6. **Fix what's worth fixing**, then walk the task again. A fix can bring its own problem. If you were asked only to
   review, propose the fixes and stop.

Problems that were there before the change count when the change puts them in front of people; say that they're older.
Several findings with one cause are one finding.

Several independent reviewers find more than one does. For a large or important flow, if you can start subagents and
the user is fine with the cost, have two or three review separately without seeing each other's findings, then merge.
Not when you are one of those subagents.

## The ten heuristics

1. **Visible status.** Can the person see what's happening and that their action worked? Do they see the effect of a
   choice before they commit to it, especially an effect somewhere else in the app?
2. **Their words, their world.** Is it said in words this person uses, in an order that makes sense to them? No
   internal names, no unexplained units or abbreviations.
3. **Control and freedom.** Is there a clear way out of every step? Can they undo, or put one thing back without
   losing other work?
4. **Consistency.** Does the same word or control do the same thing everywhere in the app, and what it does on this
   platform?
5. **Preventing errors.** Could the mistake be made impossible, rather than reported? Good defaults, limits, and
   controls that keep values valid come before messages. Confirm only what is costly to undo.
6. **Recognize, don't recall.** Is what they need in sight, where the question arises? Can they start the change where
   they see the value? Must they carry anything in their head from another screen?
7. **Quick for regulars.** Is the frequent case short? Are there shortcuts that don't get in a newcomer's way?
8. **Only what matters.** Does each element earn its place? Does the main action stand out from the rest?
9. **Recovering from errors.** Does the message say in plain words what is wrong and what to do, next to the problem,
   and offer the fix itself where it can?
10. **Help in place.** Does it work without an explanation? Where it can't, is the explanation short and beside the
    thing it explains?

### Controls

- A slider suits "about this much". When the exact value matters, NN/g says to use another control: a
  field, steps or choices. If a slider stays, put one of those beside it. Keep the label and value beside or above the
  track, where a finger doesn't cover them; use steps large enough to land on.
- A disabled button needs a visible reason nearby, or people think the app is broken.
- When values depend on each other, let the interface keep them consistent and show what moved.

## Severity

Weigh how many people will meet it, how often, and what it costs them: a mild problem nearly everyone meets can matter
more than a bad one almost nobody does.

- **Blocks:** the person can't finish, does the wrong thing without noticing (a note they'd likely miss doesn't
  count as noticing), or loses work. Fix before finishing.
- **Slows:** they get there, but hesitate, search or repeat steps. Fix, or say why not.
- **Minor:** noticed, no real cost. Fix if it's quick; otherwise list it.

## Report

Keep it short, most serious first:

```
Usability review: <person, task, device>
Looked at: <screenshots, running app or code only>
Fixes below are <made / proposed only>.

The walk: <the steps, one line each>

Blocks
- <Where>: <what happens to the person>. (Heuristic 6: recognize, don't recall)
  Fix: <the change>.
Slows
- ...
Minor
- ...

Works well, keep: <what a fix mustn't remove>
Not checked: <anything you couldn't see or try>
```

When nothing is wrong at a level, leave the level out, and don't invent findings to fill one. When a heuristic and the
platform's guidelines disagree, say so, and usually follow the platform: people know its conventions from every other
app.

This is an expert review, not a test with people. If someone who uses the product has said what confused them, that
outranks this checklist: start from their words.
