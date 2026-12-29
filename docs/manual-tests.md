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
