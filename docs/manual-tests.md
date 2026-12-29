# Manual tests

Things that automated tests cannot prove. Run them on a real Android phone and a real iPhone.

## Setup for staging

1. Create the Supabase project in an EU region (docs/03 3.10).
2. Apply the database: `npx supabase link`, then `npx supabase db push`. Load `supabase/seed.sql` in the SQL editor.
3. In **Authentication > Email templates**, put `{{ .Token }}` in both "Magic link or OTP" and "Confirm sign up", and remove the link. The app asks for a code, not a link.
4. Put the project URL and the **publishable** key in `app/env/staging.json`. Never the secret key.
5. Set up your own email sender (SMTP) before anyone outside the project tests.

Start the app with the command in the README.

## P07: Sign-in

| # | Do this | Expect |
|---|---|---|
| 1 | Send a code without the 16+ box | A message. No new user in Supabase |
| 2 | Tick the box and send a code | The email arrives with a code and no link |
| 3 | Type a wrong code | "That code is wrong or too old." |
| 4 | Type the right code | Username screen. The country fits the phone |
| 5 | Choose a name that another test user has | "That username is taken" and three others |
| 6 | Turn on flight mode and tap Continue, then turn it off and tap again | A message, then it works. One profile row |
| 7 | Close the app fully and open it | Still signed in |
| 8 | Close the app, turn on flight mode, open it | "We could not reach the server." Try again works later |
| 9 | Delete the user's sessions in Supabase, wait an hour, open the app | Sign-in screen with "Your sign-in has ended" |
| 10 | Sign out, then press back | The app closes. No earlier screen appears |
| 11 | Tap "Look around first" and open every tab | Market and Discover open. Others lead to Welcome |
| 12 | Set the text size to the largest | Nothing is cut off. Every button can be reached |
| 13 | Turn on TalkBack or VoiceOver and sign up | Every field and message is read out |

iPhone only: the code from the email is offered above the keyboard, if the Mail app is used.

## P13: Team

First open a gameweek: load `supabase/seed.sql`, then run `supabase/dev_open_gameweek.sql` in the SQL editor. Only do this on a staging project with test data. Then tap "Use a test squad" after sign-up.

| # | Do this | Expect |
|---|---|---|
| 1 | Hold a defender and drag him over the pitch | He follows the finger without stutter. Legal targets stay bright |
| 2 | Drop him on a bench player | They swap. "Saving…", then "Saved" |
| 3 | Drop a goalkeeper on an outfield player | A reason appears. Nothing changes |
| 4 | Hold a card and scroll the page with another finger | No card gets lost |
| 5 | Swap two players and close the app at once. Open it again | The swap is saved |
| 6 | Turn on flight mode and swap | The lineup goes back, with a message |
| 7 | Open the same account on two phones. Change both | The second says that the team changed, and shows the latest |
| 8 | Edit squad: remove three players, sign others in other positions | Lines stay centred. Missing players, cost and bank are right |
| 9 | Press back in Edit squad and choose Discard | The squad is as before |
| 10 | Save an edited squad | The Team screen shows it. The bank matches `squads.bank` |
| 11 | Do 2, 8 and 10 with TalkBack or VoiceOver, in list view too | Everything can be reached and is read out |
| 12 | Set the text size to the largest | Nothing is cut off |

## P16: Weekly job

On staging only. Put `DATABASE_URL` in `worker/.env`: Supabase > Connect > Direct connection. Never commit it or paste it into a chat.

| # | Do this | Expect |
|---|---|---|
| 1 | Run `npm run weekly` in the middle of a gameweek | "Nothing is due", or only the daily standings |
| 2 | Set `closes_at` of the open gameweek to a minute ago and run it again | "close N". The app shows the next gameweek and 2 more free transfers |
| 3 | Run it once more | "Nothing is due" |
| 4 | Set `closes_at` of that gameweek to 25 hours ago and run it | "finalise N". Coins, league table and awards appear |
| 5 | Start `npm run weekly -- --watch`, then turn the internet off and on | An alert every minute, then it goes on by itself |
