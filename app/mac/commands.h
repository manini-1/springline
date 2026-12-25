// Every line that the menus, the toolbar, the sidebar and the settings window can send to the app.
// Each is a constant such as HeadroomDaysAll, so a control can't send a line that isn't here.
//
// State.read in app/chrome.blood has to understand exactly these, and scripts/check-bridge.py compares
// the two. Blood can't read a C header, or there would be only one list.
#pragma once
#import <Foundation/Foundation.h>

#define HEADROOM_COMMANDS(line)                  \
    line(HeadroomGoLimits, "screen limits")      \
    line(HeadroomGoTokens, "screen tokens")      \
    line(HeadroomGoSources, "screen sources")    \
    line(HeadroomModeUsed, "mode used")          \
    line(HeadroomModeLast, "mode last")          \
    line(HeadroomDaysToday, "days 1")            \
    line(HeadroomDays7, "days 7")                \
    line(HeadroomDays30, "days 30")              \
    line(HeadroomDaysAll, "days 0")              \
    line(HeadroomByAgent, "by agent")            \
    line(HeadroomByModel, "by model")            \
    line(HeadroomByProject, "by project")        \
    line(HeadroomViewChart, "view chart")        \
    line(HeadroomViewTable, "view table")        \
    line(HeadroomCache, "cache")                 \
    line(HeadroomRefresh, "refresh")             \
    line(HeadroomRefreshTokens, "refresh-tokens") \
    line(HeadroomCopy, "copy")                   \
    line(HeadroomSettingsWindow, "settings")     \
    line(HeadroomAutoAmounts, "amounts auto")    \
    line(HeadroomUsedAmounts, "amounts used")    \
    line(HeadroomLeftAmounts, "amounts left")    \
    line(HeadroomAutoLook, "appearance auto")    \
    line(HeadroomLightLook, "appearance light")  \
    line(HeadroomDarkLook, "appearance dark")    \
    line(HeadroomRestart, "restart")             \
    line(HeadroomAlertSettings, "notes")         \
    /* These come with a value behind them: 0 or 1, a percentage, or an id from the app's own list. */ \
    line(HeadroomAlertDry, "dry")                \
    line(HeadroomAlertNear, "near")              \
    line(HeadroomAlertBack, "back")              \
    line(HeadroomCount, "count")                 \
    line(HeadroomLevel, "level")                 \
    line(HeadroomTray, "tray")                   \
    line(HeadroomLook, "look")

#define HEADROOM_CONSTANT(name, text) name,
typedef NS_ENUM(NSInteger, HeadroomCommand) { HEADROOM_COMMANDS(HEADROOM_CONSTANT) };
#undef HEADROOM_CONSTANT
