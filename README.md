# rsg-pizza

> **For FiveM for GTA V Enhanced only.** Not tested on a live server.

A pizza delivery job. Players sign up at a Pizza This... restaurant, get a Pizza Boy scooter with five pizzas and bring them to customers around the city. Hot pizzas earn tips, and a load delivered entirely hot earns a bonus. It follows the game's own pizza deliveries: the same three restaurants, 50 addresses, customers and handover animations.

1. Go to a **Pizza This...** restaurant (pizza icon on the map) and sign up. This makes pizza rider your working job; switch between jobs with `/jobs`.
2. Choose **Start shift** at the door. A scooter with a full tank and five pizzas appears outside.
3. Get on. All five addresses show on your map, with the route to the nearest one. The pizzas stay hot for 10 minutes.
4. Park near the customer, walk to the marker with the pizza box and press **E**.
5. When all five are delivered, stop at any of the three restaurants to load the next five.
6. End the shift at a restaurant door, or anywhere with `/pizzashift`.

## Install
1. Requires rsg-core 2.11.4 or newer (it adds the `pizza` job). rsg-target, rsg-fuel, rsg-economy (1.2.2 adds the wage) and rsg-anticheat are used when they run. Add `ensure rsg-pizza` to server.cfg after them.
2. No database tables and nothing to import.
3. If you keep your own rsg-core config, add this to `Config.Jobs`: `pizza = { label = 'Pizza Rider', grades = { [0] = 'Rider' } },`
4. The scooter came with the Bottom Dollar Bounties update, so the server needs a game build that has it.

Settings: `shared/config.lua` (pay, timers, distances, camera) and `shared/locations.lua` (restaurants and addresses). Language: `setr rsg_locale "en"` (en, de, el, es, fr, ja, nl, pl, pt-br, ro).

See DOCS.md for details.

## Discord log
Uses the shared webhook system of rsg-core, channel `pizza`. Set `set rsg_webhook_pizza "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Logged: new riders (`Config.LogHire`), the end of every shift with pizzas and earnings (`Config.LogShift`) and, off by default, every finished load (`Config.LogRuns`).

## Reputation (1.1.0)
Every pizza gives 1 point, and a load delivered entirely hot 2 extra. This is honest work, so it raises the Citizen reputation when rsg-reputation is running. Change it with `Config.Reputation`.

## 1.2.0: job centre
With rsg-jobcentre running, signing up sends an application, and finished work counts for the weekly job report. Without it everything works as before. Requires rsg-core 2.16.0.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store
