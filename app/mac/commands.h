// Every line that the menus, the toolbar and the settings can send to the app.
// Each is a constant such as SpringlineByModel, so a control can't send a line that isn't here.
//
// State.read in app/chrome.blood has to understand exactly these, and scripts/check-bridge.py compares
// the two. Blood can't read a C header, or there would be only one list.
#pragma once
#import <Foundation/Foundation.h>

#define SPRINGLINE_COMMANDS(line)                  \
    line(SpringlineGoLimits, "screen limits")      \
    line(SpringlineGoTokens, "screen tokens")      \
    line(SpringlineModeUsed, "mode used")          \
    line(SpringlineModeLast, "mode last")          \
    line(SpringlineByAgent, "by agent")            \
    line(SpringlineByModel, "by model")            \
    line(SpringlineByProject, "by project")        \
    line(SpringlineByKind, "by kind")              \
    line(SpringlineUnitTokens, "unit tokens")      \
    line(SpringlineUnitCost, "unit cost")          \
    line(SpringlineUnitSessions, "unit sessions")  \
    line(SpringlineUnitReplies, "unit replies")    \
    line(SpringlineDay, "period day")              \
    line(SpringlineWeek, "period week")            \
    line(SpringlineMonth, "period month")          \
    line(SpringlineYear, "period year")            \
    line(SpringlineViewLines, "view lines")        \
    line(SpringlineViewBars, "view bars")          \
    line(SpringlineViewTable, "view table")        \
    line(SpringlineCache, "cache")                 \
    line(SpringlineRefresh, "refresh")             \
    line(SpringlineRefreshTokens, "refresh-tokens") \
    line(SpringlineRefreshBoth, "refresh-both")    \
    line(SpringlineBack, "back")                   \
    line(SpringlinePressStatus, "status")          \
    line(SpringlineCopy, "copy")                   \
    line(SpringlineExport, "export")               \
    line(SpringlineOpenSettings, "settings open")  \
    line(SpringlineCloseSettings, "settings close") \
    line(SpringlineOpenAgents, "settings agents")  \
    line(SpringlineAutoAmounts, "amounts auto")    \
    line(SpringlineUsedAmounts, "amounts used")    \
    line(SpringlineLeftAmounts, "amounts left")    \
    line(SpringlineAutoLook, "appearance auto")    \
    line(SpringlineLightLook, "appearance light")  \
    line(SpringlineDarkLook, "appearance dark")    \
    line(SpringlineRestart, "restart")             \
    line(SpringlineSamples, "samples")             \
    line(SpringlineOwn, "own")                     \
    line(SpringlineAlertSettings, "notes")         \
    line(SpringlineArchLeft, "left")               \
    line(SpringlineArchLanded, "landed")           \
    line(SpringlineShowOnce, "unfold")             \
    /* These come with a value behind them: 0 or 1, a percentage, or an id from the app's own list. */ \
    line(SpringlineAlertDry, "dry")                \
    line(SpringlineAlertNear, "near")              \
    line(SpringlineAlertBack, "back")              \
    line(SpringlineCount, "count")                 \
    line(SpringlineLevel, "level")                 \
    line(SpringlineTray, "tray")                   \
    line(SpringlineCheckEvery, "every")            \
    line(SpringlineLook, "look")                   \
    /* And these with an agent's id. */           \
    line(SpringlineOpenAgent, "agent")             \
    line(SpringlineAgentOn, "agent-on")            \
    line(SpringlineAgentOff, "agent-off")          \
    line(SpringlinePayUnfold, "pay")               \
    line(SpringlinePayEarlier, "pay-earlier")      \
    line(SpringlinePayPage, "pay-page")            \
    line(SpringlinePayUndo, "pay-undo")            \
    /* Which of the agent's prices, or which offer, comes behind the id, then what someone typed. */ \
    line(SpringlinePayAmount, "pay-amount")        \
    line(SpringlinePayFrom, "pay-from")            \
    line(SpringlinePayDrop, "pay-drop")            \
    line(SpringlinePayOffer, "pay-offer")

#define SPRINGLINE_CONSTANT(name, text) name,
typedef NS_ENUM(NSInteger, SpringlineCommand) { SPRINGLINE_COMMANDS(SPRINGLINE_CONSTANT) };
#undef SPRINGLINE_CONSTANT
