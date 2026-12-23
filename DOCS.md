# rsg-pizza documentation

> **For FiveM for GTA V Enhanced only.**

## Overview
A pizza delivery job for players. The server picks the addresses, runs the clock, checks positions and pays. The client shows the route, the pizza box and the handover.

## Requirements
rsg-core 2.11.4 or newer (job `pizza`, Discord channel `pizza`). Optional: rsg-target (without it a marker and the E key are used), rsg-fuel, rsg-economy, rsg-anticheat, rsg-reputation.

## A shift
| Stage | What happens |
|---|---|
| `mount` | The scooter is loaded. The clock starts when the rider gets on |
| `deliver` | The addresses can be served in any order. The rider walks to the marker and presses E |
| `return` | All pizzas are delivered. Stopping the scooter within `ReturnRadius` of any restaurant loads the next ones and refills the tank |

A shift ends when the rider ends it, changes job, is knocked out, wrecks the scooter, stays off it for `IdleSeconds` or needs longer than `RunTimeout` for one stage of a load (delivering, or getting back afterwards). The scooter is removed 6 seconds later (at once on logout). Money already earned is kept.

## Addresses
Each load has `Stops` different addresses, picked at random between `Distance.min` and `Distance.max` metres (straight line) from the restaurant. The addresses of the last load are only used again when there are too few others.

## Handover
One of three game animations plays with a random customer from `Config.Customers`, filmed by the game's own camera (`Config.HandoverCamera`). The customer and that box exist only on the rider's screen. When a model or animation cannot be loaded the pizza is delivered without the animation.

## Pay
- Every pizza: `Pay.delivery`. A hot pizza adds a random tip from `Pay.tip.min` to `Pay.tip.max`.
- When the whole load was delivered hot: `Pay.bonus`.
- Pizzas go cold `HotSeconds` after the rider gets on the scooter. Cold pizzas are still paid, without tips or the bonus.
- rsg-economy's fare multiplier is applied to all of it. Ledger reason: `job:pizza`.
- With the default settings a load pays $125 to $160 when hot and $75 when cold. The wage per payday is set in rsg-economy `Config.Payroll.Wages.pizza`.

## Reputation
Needs rsg-reputation (optional: without it the job works the same and gives no reputation). The points go to its Citizen track and show in its history. Its daily limit of 250 points a track applies to all sources together.
- Every pizza, hot or cold: `delivery` (1).
- The whole load delivered hot: `allHot` (2) extra, so a hot load gives 7 points.
Points are only given after the pay went through. Change them in `Config.Reputation`, or set it to `false` for none.

## Configuration
`shared/config.lua`:
| Option | Purpose |
|---|---|
| `Job`, `Grade`, `OpenHiring` | Job name in rsg-core, grade for new riders, and whether anyone may sign up |
| `CounterDistance`, `UseTarget`, `Command`, `Blip` | The restaurant door, rsg-target, shift command and map icon |
| `Bike` | Model, plate letters and fuel |
| `Stops`, `Distance`, `HotSeconds` | Pizzas in a load, how far away they go and how long they stay hot |
| `Pay`, `PayTo` | Pay (see above) and the account it goes to |
| `Reputation` | Reputation points (see above) |
| `HandoverCamera` | `false` keeps the normal view during the handover |
| `CarryDistance`, `BikeDistance`, `ReturnRadius` | When the box is carried, how near the scooter must be, and where new pizzas are loaded |
| `RunTimeout`, `IdleSeconds`, `StartCooldown` | Timers in seconds |
| `MaxSpeed` | Fastest believable average speed in m/s |
| `Customers` | Ped models |
| `PanelPosition` | `right`, `left`, `top-left` or `top` |
| `LogHire`, `LogShift`, `LogRuns` | Discord log switches |

`shared/locations.lua` holds `Config.Restaurants` (door and parking bays) and `Config.Addresses` (`spot`, `scene`, and `altCam` for the one address where the game uses its other camera). A bay with a vehicle within 2.5 m is skipped.

## Commands
`/pizzashift` starts a shift at a restaurant and ends it anywhere (`Config.Command`).

## Exports
Client: `IsOnShift()`. Server: `IsOnShift(src)`, and `GetRiders()` with the server ids of everyone on a shift.

## Database
None. Nothing to import. A shift is not kept after a logout or restart.

## Security
Position, job, scooter and stage are checked on the server for every step. The client only sends which stop of the load it is at (1 to `Stops`); it sends no positions or amounts. A stop is closed before it is paid, so it cannot be paid twice. A delivery that is faster than `MaxSpeed` allows is not paid and is reported to rsg-anticheat (`pizza_delivery`). Signing up and starting a shift need the player at a restaurant, and shifts have a cooldown.

## Notes
- Check in game: the parking bays, the doors, how the box sits in the rider's hands and the handover camera at a few addresses.
- Languages: en, de, el, es, fr, ja, nl, pl, pt-br, ro.

## Discord log
Uses the shared webhook system of rsg-core, channel `pizza`. Set `set rsg_webhook_pizza "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Events: `hire`, `shift`, `run` (`Config.LogHire`, `LogShift`, `LogRuns`). Use `/webhooktest pizza` to check it.

## 1.1.1: fixes

- Unused code removed.

## 1.2.0: job centre
With rsg-jobcentre running, signing up sends an application, and finished work counts for the weekly job report. Without it everything works as before. Requires rsg-core 2.16.0.

## Support
https://buymeacoffee.com/rexshack · https://rexshack.tebex.store
