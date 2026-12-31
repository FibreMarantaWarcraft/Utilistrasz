local _, addon = ...
local log = addon.updateLog

-- Initial development overview. Add real release notes here when shipping changes.
local function overview(name, title, description)
    log:Register(name, {
        title = title, revision = "2027.01-overview-1",
        entries = { { version = "2027.01 development overview", changes = { description } } },
    })
end

overview("FibreMaranta-Utilistrasz", "Utilistrasz", "Shared bootstrap, settings and persistent Error Catcher.")
overview(
    "FibreMaranta-Utilistrasz_ActionButtons",
    "Action Buttons",
    "Retail resource and cost labels. Forever next-melee action highlight."
)
overview("FibreMaranta-Utilistrasz_Ammo", "Ammunition", "Ranged ammunition counts and confirmed vendor restocking.")
overview(
    "FibreMaranta-Utilistrasz_AuctionDeals",
    "Auction Deals",
    "Player-requested below-vendor auction scans and live purchase verification."
)
overview("FibreMaranta-Utilistrasz_AuctionHouse", "Auction House", "Auction House quality-of-life filters.")
overview(
    "FibreMaranta-Utilistrasz_Auras",
    "Auras",
    "Compact aura HUD with collapse, type/update cues, cancellation and effect summaries."
)
overview(
    "FibreMaranta-Utilistrasz_Characters",
    "Character Management",
    "Character-sheet manager, copy-ready current character details, default bank alt and per-profession crafter/bank destinations."
)
overview(
    "FibreMaranta-Utilistrasz_CharacterSheet",
    "Character Sheet",
    "Character-sheet annotations such as secondary-stat DR warnings."
)
overview(
    "FibreMaranta-Utilistrasz_CraftingPlanner",
    "Crafting Planner",
    "Named crafting plans and material totals from observed recipes."
)
overview("FibreMaranta-Utilistrasz_DamageMeter", "Damage Meter", "Midnight-safe My Targets / ST Peaks extensions.")
overview(
    "FibreMaranta-Utilistrasz_DelveCompanion",
    "Delve Companion",
    "Exact Nemesis marker cues, Valeera progression display and activity HUD layering."
)
overview(
    "FibreMaranta-Utilistrasz_DelveJournal",
    "Delve Journal",
    "Achievements-tab Delve history with progress and observed rewards."
)
overview("FibreMaranta-Utilistrasz_DPSHistory", "DPS History", "Historical DPS sessions, comparisons and trends.")
overview(
    "FibreMaranta-Utilistrasz_EquipmentSets",
    "Equipment Sets",
    "Native equipment sets with three slot scopes and active-set automatic saving."
)
overview(
    "FibreMaranta-Utilistrasz_Friends",
    "Friends Notebook",
    "Persistent friends notebook, remembered alts, notes and reversible display visibility controls."
)
overview("FibreMaranta-Utilistrasz_Guild", "Guild", "Guild roster search and ambient guild-presence HUD.")
overview("FibreMaranta-Utilistrasz_GuildGuard", "Guild Guard", "Friction against accidental guild leaving.")
overview(
    "FibreMaranta-Utilistrasz_Inventory",
    "Inventory",
    "Bounded bags and bank observations for account characters."
)
overview(
    "FibreMaranta-Utilistrasz_ClassMail",
    "Class Mail",
    "Class reagent routing, scoped primary/secondary alts, per-item preferences and assisted native draft addressing."
)
overview(
    "FibreMaranta-Utilistrasz_MailRecommendations",
    "Mail Recommendations",
    "Mailbox recommendations from remembered character needs. Prepares suggested item mail without sending it."
)
overview(
    "FibreMaranta-Utilistrasz_MapTab_Delves",
    "Map Tab: Delves",
    "World Map Delves tab with live Bountiful/variant state and route estimates."
)
overview("FibreMaranta-Utilistrasz_PetDiets", "Pet Diets", "Pet food markers and diet tooltips.")
overview(
    "FibreMaranta-Utilistrasz_ProfessionMail",
    "Profession Mail",
    "Mailbox profession tracking, saved crafters, material routing and assisted multi-mail preparation."
)
overview(
    "FibreMaranta-Utilistrasz_QuestLevels",
    "Quest Levels",
    "Quest levels, map filtering and quest offer annotations."
)
overview("FibreMaranta-Utilistrasz_QuietMode", "Social Cooldown", "Timed Social Cooldown / recovery lock.")
overview("FibreMaranta-Utilistrasz_RecordingMode", "Recording Mode", "Recording privacy and name anonymisation.")
log:Register("FibreMaranta-Utilistrasz_SeamlessMap", {
    title = "Seamless Map", revision = "2027.01-overview-1",
    entries = {
        { version = "2027.01 development overview", changes = {
            "Pannable outdoor atlas and lazy dungeon and Delve floor maps use installed Blizzard map art.",
        } },
        { version = "2026.11", changes = {
            "Added a World Map launcher and multi-floor dungeon and Delve navigation.",
            "Added zone search, Follow, resizing and viewport tile reuse.",
            "Instance position markers and Follow remain unavailable when the client cannot provide coordinates.",
        } },
    },
})
overview(
    "FibreMaranta-Utilistrasz_SpellSounds",
    "Spell Sounds",
    "Additional mapped player-spell sounds and Spellbook editor."
)
overview(
    "FibreMaranta-Utilistrasz_TalentTemplates",
    "Talent Templates",
    "Independent named talent rank templates with advisory budget and prerequisite information."
)
overview(
    "FibreMaranta-Utilistrasz_Tracker",
    "Content Tracker",
    "Compact movable tracker with Suggested Content, current activity, gearing, events, Delves and quests."
)
overview(
    "FibreMaranta-Utilistrasz_UpgradesMail",
    "Upgrades Mail",
    "Read-only historical alt equipment comparison, near-level window."
)
overview(
    "FibreMaranta-Utilistrasz_VendorCraft",
    "VendorCraft",
    "Profession tab ranking remembered craftable items by NPC vendor value."
)
overview(
    "FibreMaranta-Utilistrasz_CVARProfiles",
    "CVAR Profiles",
    "Named CVar profiles with explicit application and optional login loading."
)

overview(
    "FibreMaranta-Utilistrasz_GeneralSettings",
    "General Settings",
    "Controls self-highlight and selection circles, and supported dungeon pet taunt autocast."
)

