// Every line that the menus, the toolbar and the settings can send to the app.
// Each is a constant such as HeadroomByModel, so a control can't send a line that isn't here.
//
// State.read in app/chrome.blood has to understand exactly these, and scripts/check-bridge.py compares
// the two. Blood can't read a C header, or there would be only one list.
#pragma once
#import <Foundation/Foundation.h>

#define HEADROOM_COMMANDS(line)                  \
    line(HeadroomGoLimits, "screen limits")      \
    line(HeadroomGoTokens, "screen tokens")      \
    line(HeadroomModeUsed, "mode used")          \
    line(HeadroomModeLast, "mode last")          \
    line(HeadroomByAgent, "by agent")            \
    line(HeadroomByModel, "by model")            \
    line(HeadroomByProject, "by project")        \
    line(HeadroomByKind, "by kind")              \
    line(HeadroomUnitTokens, "unit tokens")      \
    line(HeadroomUnitCost, "unit cost")          \
    line(HeadroomUnitSessions, "unit sessions")  \
    line(HeadroomUnitReplies, "unit replies")    \
    line(HeadroomDay, "period day")              \
    line(HeadroomWeek, "period week")            \
    line(HeadroomMonth, "period month")          \
    line(HeadroomYear, "period year")            \
    line(HeadroomViewLines, "view lines")        \
    line(HeadroomViewBars, "view bars")          \
    line(HeadroomViewTable, "view table")        \
    line(HeadroomCache, "cache")                 \
    line(HeadroomRefresh, "refresh")             \
    line(HeadroomRefreshTokens, "refresh-tokens") \
    line(HeadroomRefreshBoth, "refresh-both")    \
    line(HeadroomBack, "back")                   \
    line(HeadroomPressStatus, "status")          \
    line(HeadroomCopy, "copy")                   \
    line(HeadroomExport, "export")               \
    line(HeadroomOpenSettings, "settings open")  \
    line(HeadroomCloseSettings, "settings close") \
    line(HeadroomOpenAgents, "settings agents")  \
    line(HeadroomAutoAmounts, "amounts auto")    \
    line(HeadroomUsedAmounts, "amounts used")    \
    line(HeadroomLeftAmounts, "amounts left")    \
    line(HeadroomAutoLook, "appearance auto")    \
    line(HeadroomLightLook, "appearance light")  \
    line(HeadroomDarkLook, "appearance dark")    \
    line(HeadroomRestart, "restart")             \
    line(HeadroomAlertSettings, "notes")         \
    line(HeadroomArchLeft, "left")               \
    line(HeadroomArchLanded, "landed")           \
    line(HeadroomShowOnce, "unfold")             \
    /* These come with a value behind them: 0 or 1, a percentage, or an id from the app's own list. */ \
    line(HeadroomAlertDry, "dry")                \
    line(HeadroomAlertNear, "near")              \
    line(HeadroomAlertBack, "back")              \
    line(HeadroomCount, "count")                 \
    line(HeadroomLevel, "level")                 \
    line(HeadroomTray, "tray")                   \
    line(HeadroomCheckEvery, "every")            \
    line(HeadroomLook, "look")                   \
    /* And these with an agent's id. */           \
    line(HeadroomOpenAgent, "agent")             \
    line(HeadroomAgentOn, "agent-on")            \
    line(HeadroomAgentOff, "agent-off")          \
    line(HeadroomPayUnfold, "pay")               \
    line(HeadroomPayEarlier, "pay-earlier")      \
    line(HeadroomPayPage, "pay-page")            \
    line(HeadroomPayUndo, "pay-undo")            \
    /* Which of the agent's prices, or which offer, comes behind the id, then what someone typed. */ \
    line(HeadroomPayAmount, "pay-amount")        \
    line(HeadroomPayFrom, "pay-from")            \
    line(HeadroomPayDrop, "pay-drop")            \
    line(HeadroomPayOffer, "pay-offer")

#define HEADROOM_CONSTANT(name, text) name,
typedef NS_ENUM(NSInteger, HeadroomCommand) { HEADROOM_COMMANDS(HEADROOM_CONSTANT) };
#undef HEADROOM_CONSTANT
