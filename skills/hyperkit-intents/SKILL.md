---
name: hyperkit-intents
description: Use when giving a Hyperkit app Siri, Shortcuts, Spotlight actions or a widget: App Intents that ask the server as the person signed in to the pages, with no API and no token. Covers what goes in the app, what the server answers, and how to check it.
---

# Intents

`ShellSession` (README, "Siri, Shortcuts and anything else without a page";
protocol, "Requests without a page") is the whole of Hyperkit's part. Read
both first.

## Where each thing goes

- **The server** says the words and makes the documents. An intent's answer
  is a page the server already has, in `text/plain` or the type of a file.
  Write the sentence on the server: it then changes with a deploy.
- **The app** declares the intents: a type per thing people ask for, its
  parameters, and the phrases in one `AppShortcutsProvider`. Apple reads
  these from the build, so a new intent or phrase is a new build. Keep each
  `perform` to a request and a result.
- **Hyperkit** carries the session. Nothing about an intent is on the wire.

## Order of work

1. Pick the page that already answers the question (a search, a record).
   Make it answer `text/plain` with a sentence a person would say. Test that
   on the server: the sentence for one match, for none, for many.
2. For something that changes data, use the page's form. Check it answers
   the type the intent will ask for after it saves (a redirect is followed).
3. Answer `401` to these requests when nobody is signed in. A redirect to a
   sign-in page reads as a failure with no reason.
4. Write the intent. Free text is a `String` parameter with a
   `requestValueDialog`: Siri asks for it. A phrase cannot hold free text,
   only the app's name and parameters that are entities or enums.
5. Give the app's URLs from links the server documents, under the origin. If
   a page is per account, have the server offer one address that finds the
   account and redirects.

## Checks

- The server's tests cover each format and the refusals.
- In a simulator, run the intent's work from the app's own code, signed in
  through a page, and once signed out.
- On a device: say each phrase, run each from Shortcuts with the app closed,
  and again after the device has restarted and the app has not been opened.

## Traps

- **One session per piece of work.** A form's token belongs to the session
  that loaded the page. Load and submit with the same `ShellSession`.
- **The intent runs with the app in the background.** Anything that needs
  the app in front (a print dialog, a picker) has to be settled beforehand
  in the app, or the intent has to open the app.
- **Do not copy cookies anywhere else.** They stay in the web views' store
  and the session's memory.
