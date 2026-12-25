# 5. UI/UX Specification

## 5.1 Design principles

1. **One question per screen.** Lineup answers "Is my team ready?". Market answers "Who should I buy?".
2. **Player first, number second, table last.** A table is always one tap further away.
3. **Show the reason.** Every point total, price change and block explains itself.
4. **Blue and white.** Deep blue ground, brighter blue pitch, white for the thing to do next.

**Visual direction:** three steps of blue instead of grey or black, with white text and white main buttons. No neon gradients, glass effects or glowing borders. Only Epic and Legendary cosmetics may use visual effects, so they feel earned.

## 5.2 Design system

### Colour

| Token | Hex | Use | Contrast on `surface` |
|---|---|---|---|
| `base` | #0A2A66 | App background | – |
| `surface` | #123A82 | Cards, sheets | – |
| `raised` | #1B4A9C | Inputs, selected rows, secondary buttons | – |
| `line` | #8FADE0 | Input borders, focusable edges | 4.7:1 |
| `text` | #FFFFFF | Main text | 10.8:1 |
| `muted` | #C6D6F2 | Secondary text | 7.3:1 |
| `faint` | #B3C6E8 | Placeholders | 6.2:1 |
| `accent` | #FFFFFF | Primary buttons, captain, active tab | 10.8:1 |
| `onAccent` | #0A2A66 | Text on accent | 13.7:1 on accent |
| `up` | #5EEAD4 | Price rise, win, good percentile | 7.3:1 |
| `down` | #FFB48A | Price fall, loss, poor percentile | 6.2:1 |
| `danger` | #FFABAB | Errors, red card | 6.0:1 |
| `live` | #8CF5B5 | Live now, player has played | 8.1:1 |
| `pitch` | #2A6AD4 | Default pitch | `text` on it 5.1:1 |

- **Blue and white is the brand.** White fills mark the thing to do next; everything else is a shade of blue.
- Teal and orange carry meaning only. They are readable with red-green colour blindness, and an arrow and a sign always accompany them.
- Rarity: Common `muted`, Rare #9CCBFF, Epic #D6BEFF, Legendary #FFD166, always with the rarity name.
- Tokens are semantic, so a white-background theme can be added without touching widgets.

### Typography

| Style | Font | Size / line | Use |
|---|---|---|---|
| `score` | Barlow Condensed 700 | 44 / 44 | Gameweek points |
| `title` | Barlow Condensed 600 | 26 / 30 | Screen titles |
| `heading` | Barlow 600 | 18 / 24 | Section heads, player name |
| `body` | Barlow 400 | 16 / 24 | Text |
| `label` | Barlow 500 | 14 / 18 | Buttons, chips, meta |
| `micro` | Barlow 500 | 12 / 16 | Pitch card only |

- Tabular figures on for all points, prices and stats, so columns align and live numbers do not jump.
- Barlow is under the SIL Open Font License. Bundle the files; do not download at runtime. Use Noto Sans for scripts Barlow lacks.
- Sentence case everywhere. No all-caps labels.

### Spacing, shape, elevation

- Spacing: 4, 8, 12, 16, 24, 32, 48. Screen margin 16; between sections 32.
- Radius: 6 for chips and inputs, 12 for cards, 20 for bottom sheets.
- Elevation is shown by a lighter surface, not shadow. The only shadow is under a card being dragged.
- Touch targets: 48 × 48 minimum. Pitch cards are 64 × 84 on a 360-wide phone.

### Components

| Component | Variants |
|---|---|
| `AppButton` | primary (accent), secondary (raised), text, danger |
| `PlayerPitchCard` | normal, captain, vice, spotlight, locked, live, blank, unavailable, dragging, hidden |
| `PlayerRow` | market, owned, watchlist, compare |
| `PriceTag` | flat, up, down, with sparkline |
| `PercentileBar` | 0–100, with median tick and sample size |
| `RadarChart` | one player, two players |
| `FixtureTicker` | 3 or 6 gameweeks, difficulty 1–5 |
| `PointsBreakdownSheet` | per fixture, multiplier lines |
| `LeagueChip` | country code + league name, tier letter |
| `StatusBadge` | injured, doubtful, suspended, no match, league break, season over |
| `BudgetBar` | bank, squad value, over-budget |
| `EmptyState` | icon, one sentence, one action |
| `SkeletonBlock` | row, card, chart |
| `CosmeticTile` | owned, equipped, for sale, earnable, locked |

### Player card

```text
┌──────────────┐
│ C        7.2 │  top left: C / V / ★    top right: points or price
│   ▄▄▄▄▄▄     │  generic shirt in club colours, user's kit pattern
│   ██████     │
│  Okonkwo     │  surname, max 10 characters, then ellipsis
│  v ZAM (A)   │  next opponent; or minutes while live
└──────────────┘
```

- **No photos, badges or real kits.** Shirts are drawn from two colours and 8 patterns.
- States: locked = small padlock and flat edge; live = `live` dot plus minute; blank = 50% opacity and "No match"; unavailable = `down` corner with icon.
- Large card (profile, share image): avatar silhouette from `avatar_seed`, name, club, country code, position, price, three headline stats.

### Icons and motion

- Material Icons, outlined, 24 px; filled for the active tab. They ship with Flutter, so no extra package is needed. Every icon-only button has a semantic label.

| Motion | Spec |
|---|---|
| Pick up a card | Scale 1.06, shadow in, haptic light, 120 ms |
| Legal targets | Others dim to 40%, 150 ms |
| Drop or swap | Cards travel to place, 220 ms ease-out, haptic medium |
| Illegal drop | Returns in 220 ms; reason shown in snackbar |
| Points change | Number rolls 400 ms; card outlines once in `live` |
| Screen change | Platform default |

With Reduce Motion on, movement becomes a 100 ms fade.

## 5.3 Navigation map

Five tabs. Settings, shop and notifications sit in the top bar.

```mermaid
flowchart TD
  Launch --> Onb[Onboarding] --> SB[Squad builder] --> Team
  Launch --> Team
  subgraph Tabs
    Team[Team: lineup and live]
    Market[Market]
    Discover[Discover]
    Leagues[Leagues]
    Profile[Profile]
  end
  Team --> BD[Points breakdown]
  Team --> Chips[Chips sheet]
  Market --> Filters
  Market --> TR[Transfer review]
  Market --> PP
  Discover --> PP[Player profile]
  Discover --> WL[Watchlist]
  PP --> CMP[Compare]
  PP --> TR
  Leagues --> LD[League detail] --> RV[Rival lineup]
  Leagues --> CJ[Create or join]
  Leagues --> LB[Leaderboards]
  Profile --> INV[Inventory] --> Shop
  Profile --> SET[Settings]
```

| Route | Screen | Route | Screen |
|---|---|---|---|
| `/welcome` | Onboarding | `/leagues` | League list |
| `/sign-in` | Sign in | `/leagues/new` | Create or join |
| `/squad/new` | Squad builder | `/leagues/:id` | League detail |
| `/team` | Lineup and live | `/leagues/:id/rival/:squadId` | Rival lineup |
| `/market` | Market | `/leaderboards` | Leaderboards |
| `/market/review` | Transfer review | `/profile` | Profile |
| `/discover` | Discovery feed | `/profile/inventory` | Inventory |
| `/watchlist` | Watchlist | `/shop` | Shop |
| `/player/:id` | Player profile | `/settings` | Settings |
| `/compare/:a/:b` | Compare | `/join/:code` | Deep link: join league |

## 5.4 Core screens

**Shared states**
- **Loading:** skeletons in the final layout. No full-screen spinner.
- **Offline:** cached data with "Offline, last updated 14:02"; writes disabled.
- **Error:** what failed, and Retry. Never a raw code.
- **Maintenance (Monday close):** "Prices are updating. Back in about 20 minutes." Browsing still works.

### 1. Onboarding (4 steps, target 90 s)

```text
[1] Sample pitch, three cards from Egypt, Japan, Colombia
    "Find them before everyone else."            [Start]  I have an account
[2] Continue with Apple / Google / Email     ☐ I am 16 or older
[3] Username, country (from device, editable)
[4] Pick 3 leagues you know  → used to seed the auto-picked squad
```

- Browsing is allowed before sign-up; saving a squad needs an account.
- If the user arrived by league link, the league name shows at the top throughout, and they join automatically after creating a squad.
- Errors: username taken → 3 free suggestions. Under 16 → polite stop, nothing stored.

### 2. Squad builder

```text
 Build your squad                      12 / 15
 Bank 14.5M  ▓▓▓▓▓▓▓▓▓▓▓░░
 ┌──────────── pitch ────────────┐
 │        [FWD] [ + ] [FWD]      │
 │   [MID] [MID] [ + ] [MID] [MID]│
 │   [DEF] [DEF] [DEF] [DEF] [DEF]│
 │          [GK]  [ + ]          │
 └───────────────────────────────┘
 [ Auto-fill the rest ]      [ Continue ]
```

- Tapping `+` opens the market as a sheet, filtered to that position and the money left per open slot.
- **Auto-fill** always returns a legal squad with ≥ 4 players from tiers C–E. This teaches the idea without a tutorial.
- Continue stays enabled; if the squad is incomplete it says what is missing.
- Next step: starting 11 and captain, pre-selected by expected points.

### 3. Team: lineup and live

```text
 Gameweek 12        ● Live, about 2 min behind
      58.4                rank 4,210  ▲ 312
 [ Points | Lineup ]           Chips   Share
 ┌──────────── pitch ────────────┐
 │        ( FWD )   ( FWD )      │
 │  (MID)  (MID)  (MID)  (MID)   │
 │  (DEF)  (DEF)  (DEF)  (DEF)   │
 │            ( GK )             │
 └───────────────────────────────┘
 Bench  [GK]  1[DEF]  2[MID]  3[FWD]
 Next lock: Okonkwo, Sat 14:00
```

- One screen, two modes. **Lineup** shows opponent and price; **Points** shows live score. It opens in Points when any starter has kicked off.
- **Drag** (long press 180 ms) to a legal slot, or **tap, then tap the target**. The second method is required for accessibility and is not a hidden fallback.
- During a drag, legal targets stay bright. Dropping on an illegal one explains why: "You need at least 3 defenders."
- Tap a card: sheet with Make captain, Vice, Player profile, Transfer out.
- Changes save after 800 ms. "Saved" appears near the title. On `STALE_VERSION`: "Your team changed on another device" and a reload.
- Points mode, tap a card → breakdown:

```text
 Hassan, MID, Egypt                   15.0
 88 minutes                           +2.0
 Goal                   5 × 1.26      +6.3
 Assist                 3 × 1.26      +3.8
 Clean sheet            1 × 0.96      +1.0
 Rating 8.4                           +2.0
 Rounding                             −0.1
 Why 1.26?  Low-scoring league 1.13 · smaller league 1.08
            · tougher opponent 1.03
```

- Empty: no squad → "Build your squad".
- The rounding line appears only when displayed lines do not add up to the total.

### 4. Market

```text
 Market               Bank 3.2M   2 free transfers
 [ Search player or club            ]  Filters · 2
 (All) (GK) (DEF) (MID) (FWD)     Sort: Form ▾
 ┌───────────────────────────────────────────┐
 │ ▣ Mensah        FWD · RSA · tier E   6.1M ▲│
 │   Form 7.4   xG 0.51   Next: ●● ○○○    ☆   │
 └───────────────────────────────────────────┘
```

- Filters: league, tier, confederation, price range, age, minutes share, availability, **unlocked only (default on)**, fits my budget. Active filters show as removable chips.
- Sort: form, value, price, expected points, ownership (low first available), xG, xA est.
- Runs on the local catalogue (Drift). No server call per keystroke.
- Transfer flow: choose who leaves → list filters to position and budget → **Review**:

```text
 Out  Silva    7.4M   →   In  Mensah   6.1M
 Uses 1 of 2 free transfers. Bank after: 4.5M
                                    [ Confirm ]
```

- With hits, the button reads "Confirm for −4 points".
- Empty: "No players match. Remove 'Tier E'?" names the filter that removes the most results.

### 5. Player profile and analytics

```text
 ←                                    ☆   Compare
 [silhouette]  Mensah
               FWD, 21 · South Africa · tier E
 6.1M ▲0.3     Owned by 1.2%    Form 7.4
 [ Add to squad ]
 ─ Overview ─ Stats ─ History ─────────────
 [ Radar: 6 axes ]   vs  (Same league | All leagues)
 Based on 1,240 minutes
 Strong: Finishing 91, Duels 78
 Next 6:  2 · 3 · break · 1 · 4 · 2
 Why the price moved: underlying ▲  demand ▲
```

- **Progressive disclosure:** Overview has a radar, two sentences, fixtures and the price reason. Stats has percentile bars grouped by axis. History has form, price, ownership and per-match charts.
- Stats bar: `xG est. per 90   0.51  ▓▓▓▓▓▓▓▓░░ 84`. The value is always beside the percentile. A long press gives the definition.
- History: match list with rating, goals, assists, points; price line with ownership beneath on the same time axis (two charts, not two scales on one).
- Position map replaces the heat map: a small pitch with share of starts per slot.
- States: under 450 minutes → raw numbers and "Not enough minutes for percentiles yet". No xG feed → "est." tag. Dormant league → banner with return date.

### 6. Gameweek live (in Team, plus match list)

- Header button "Matches" opens fixtures grouped by day, **your players first**, then your watchlist, then the rest collapsed by league.
- Row: clubs as text with colour bars, score, minute, your players and their points.
- Pull to refresh works, limited to once in 15 s.
- After the final whistle: "Provisional until Tuesday 10:00 UTC", shown in local time.

### 7. Leagues

```text
 Leagues                              + Create   Join
 Your matches this week
 ┌ Lagos Legends ─ You 58.4  v  51.0 Tunde ─ 3rd ┐
 Global
 World League      4,210 of 38,400   top 11%
 Underdog League     812 of 21,900   top 4%  → Epic at 5%
 Discover leagues: Americas Cup · Asia–Africa Cup …
```

- **H2H detail:** this week's match with both pitches side by side; tabs Table, Fixtures, Reactions. Hidden rival picks show as "Not locked yet".
- **Create:** name, size (default 12), then a share sheet with the message "Join Lagos Legends on [AppName]" and the link.
- **Global detail:** what counts, your rank, a page around your rank, rewards with thresholds, end date.
- Empty: "Football is better with rivals. Start a league or join one."
- The owner sees "Start league" with the member count, and a warning that nobody can join afterwards.

### 8. Leaderboards

- Segments: Friends, Country, Global. Friends = everyone in your private leagues.
- Opens at **your own row**, with a button to the top. Pages of 50.
- Row: rank, movement, equipped frame, username, title, points.

### 9. Shop and inventory

- Shop sections: Featured (3), Pitches, Kits, Frames, Celebrations. Prices come from the store, in local currency.
- Tapping an item **previews it on your own pitch or card**, then Buy. No timers, no fake discounts, no "only 3 left".
- Inventory: All, Equipped, To earn. Earnable items show how and current progress.
- States: purchase pending → "Waiting for the store"; cancelled → return silently; already owned → "In your inventory".
- Footer, always visible: "Cosmetics never affect points."

### 10. Profile

- Banner, frame, title, username, country, badges (up to 3 featured).
- Career: best gameweek, best rank, leagues won, and **Finds**: players bought under 5% ownership who later passed 15%, with the gameweek. This is the shareable proof of scouting.
- Links: Inventory, Watchlist, Season history.

### 11. Settings

Account (email, sign-in methods, export data, delete account), Notifications (per type, quiet hours), Display (language, reduce motion, price format), Privacy (analytics consent), Help (rules, contact, report), About (licences, data credits). Deletion states what is lost, then asks the user to type their username.

### 12. Discover

- Three rows: **Rising Stars** (age ≤ 21, highest form gain), **Best Value** (form ÷ price, ≥ 270 recent minutes), **Hidden Gems** (ownership < 2%, expected points in top 10% of position, one per league).
- Each card carries one plain sentence, built from a template: "19-year-old winger in Norway. 4 goals in 5, owned by 0.4%."
- One pick each day at the top, chosen by rule, never sold.

## 5.5 Accessibility

- **Contrast:** 4.5:1 for text, 3:1 for controls. All pairs in 5.2 pass on all three backgrounds, and a test checks them.
- **Text scaling:** supported to 200%. Above 130%, pitch cards drop the opponent line and the lineup gains a list view.
- **List view** of the lineup is available to everyone from the overflow menu, and is the default when a screen reader is on.
- **Screen reader label:** "Mensah, forward, captain, 7.2 points, playing, 63 minutes."
- **Charts:** never colour alone. Two-player radar uses solid against dashed lines and different markers. Each chart has "View as table".
- **Drag** always has a tap alternative.
- Live updates announce at most once a minute.

## 5.6 Localisation

- **MVP:** English. Spanish and Brazilian Portuguese next (Should), then French, Arabic, Indonesian, Japanese.
- All text in ARB files from day one, with ICU plurals. No text joined in code.
- Use `EdgeInsetsDirectional` and test one right-to-left locale each sprint. The pitch does not mirror; the text on it does.
- Times are stored in UTC and shown in local time with the day. Numbers use the locale's separators; "M" stays for price.
- Leave 40% room for longer strings. Pitch names truncate, never shrink.
- Country codes instead of flags, which avoids disputes and unreadable icons.
- Keep names with accents; search ignores accents (`search_name`).

## 5.7 Designer hand-off

- Figma variables match the token names exactly. The `design_system` package is the source of truth once built.
- Delivery per screen: default, loading, empty and error, at 360 × 800 and 200% text.
- Cosmetics: SVG or Lottie, ≤ 150 KB each, reviewed for any likeness to a real club, kit, player or game.
