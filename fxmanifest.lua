fx_version 'cerulean'
game 'gta5'
name 'rsg-pizza'
author 'RexShack'
version '1.2.0'
repository 'https://github.com/Rexshack-FiveM/rsg-pizza'
description 'RSG pizza delivery job for FiveM for GTA V Enhanced: ride a Pizza Boy, deliver five pizzas while they are hot, earn tips'
shared_scripts { '@rsg-core/shared/locale.lua', '@rsg-core/shared/callback.lua', 'shared/config.lua', 'shared/locations.lua' }
client_scripts { 'client/main.lua' }
server_scripts { '@rsg-core/shared/economy.lua', '@rsg-core/shared/employment.lua', 'server/main.lua' }
ui_page 'html/index.html'
files { 'html/*', 'locales/*.json' }
dependencies { 'rsg-core' }
