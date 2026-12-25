# Interview guide: will casual fans pick players they don't know?

This tests risk R13 in `docs/09-risks-and-open-questions.md`, before any feature is built.

## Who

20 people aged 16–30 who watch football at least twice a month. Under-18s need a parent's agreement.

- At least 12 who are **not** close friends. Friends are kind, which hides problems.
- At least 8 who have never played fantasy football.
- Ask in: university football societies, five-a-side groups, supporters' chats, Reddit (read each group's rules on surveys first).

**Invite text**

> Hi! I'm testing an idea for a football app and need 10 minutes of honest reactions. You pick a few players on your phone and tell me what you think. Nothing to install, nothing to buy. Would you be up for it this week?

## Session (10 minutes)

1. **Before (2 min).** "Tell me about the last match you watched outside your own club's." Then: "When did you last look up a player you'd never heard of?" Past behaviour is better evidence than opinions.
2. **Test (4 min).** Give them the link. Say only: "Pick four players you'd be happy with, and think aloud." Then stay silent. If they ask what to do, answer "What would you do if I weren't here?"
3. **After (4 min).**
   - "Talk me through how you picked [each player]."
   - "What did you make of the players you didn't know?"
   - "What would make you open this again on Saturday?"
   - "What would stop you?"
4. Ask them to tap **Copy result** and send it to you.

**Do not** explain the discovery idea, mention smaller leagues, or defend a choice.

## Record

One row per person, in a sheet:

`Date | Close friend? | Played fantasy before? | Smaller-league picks (0-4) | Opened stats? | Would look up | If launched | Best quote | Main confusion`

## Decide

Of the 134 legal squads, someone picking **at random** takes 3 or more smaller-league players 22% of the time, and 1.9 on average. The result has to beat that clearly.

| Result from 20 people | Meaning | Do |
|---|---|---|
| 9 or more pick 3+ smaller-league players, **and** 8 or more say "Yes" to looking one up | Real interest | Build as planned |
| 6–8 pick 3+, or few would look one up | Mixed | Find out why from the quotes. Change discovery and wording, test 10 new people |
| 5 or fewer pick 3+ | No better than chance | Stop and rethink the concept before building features |

With 20 people, 9 or more would happen by chance only about 2% of the time.

## Limits

- Every unknown player has attractive form, so this shows interest under good conditions. Real life is harder.
- "I'd download it" is polite, not proof. Trust the picks and the past-behaviour answers more.
- It cannot test long-term interest. The beta does that.
