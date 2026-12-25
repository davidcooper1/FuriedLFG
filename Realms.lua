local addonName, ns = ...

-- The realms of each region, without spaces and hyphens, for looking up a
-- player whose realm the game does not give. By region number, as in
-- GetCurrentRegion(). There is none for China.
--
-- The names come from LibRealmInfo (https://github.com/phanx-wow/LibRealmInfo),
-- Copyright 2014-2019 Phanx, zlib license. Changed: only the names are kept,
-- some spellings are corrected and two realms are added. Its license:
--
-- This software is provided 'as-is', without any express or implied warranty. In
-- no event will the authors be held liable for any damages arising from the use
-- of this software.
--
-- Permission is granted to anyone to use this software for any purpose,
-- including commercial applications, and to alter it and redistribute it freely,
-- subject to the following restrictions:
--
-- 1. The origin of this software must not be misrepresented; you must not claim
--    that you wrote the original software. If you use this software in a product,
--    an acknowledgment in the product documentation would be appreciated but is
--    not required.
-- 2. Altered source versions must be plainly marked as such, and must not be
--    misrepresented as being the original software.
-- 3. This notice may not be removed or altered from any source distribution.

local REALMS = {
	[1] = "Aegwynn,AeriePeak,Agamaggan,Aggramar,Akama,Alexstrasza,Alleria,AltarofStorms,AlteracMountains,Aman'Thul,Andorhal,Anetheron,Antonidas,Anub'arak,Anvilmar,Arathor,Archimonde,Area52,ArgentDawn,Arthas,Arygos,Auchindoun,Azgalor,AzjolNerub,Azralon,Azshara,Azuremyst,Baelgun,Balnazzar,Barthilas,BlackDragonflight,Blackhand,Blackrock,BlackwaterRaiders,BlackwingLair,Blade'sEdge,Bladefist,BleedingHollow,BloodFurnace,Bloodhoof,Bloodscalp,Bonechewer,BoreanTundra,Boulderfist,Bronzebeard,BurningBlade,BurningLegion,Caelestrasz,Cairne,CenarionCircle,Cenarius,Cho'gall,Chromaggus,Coilfang,Crushridge,Daggerspine,Dalaran,Dalvengyr,DarkIron,Darkspear,Darrowmere,Dath'Remar,Dawnbringer,Deathwing,DemonSoul,Dentarg,Destromath,Dethecus,Detheroc,Doomhammer,Draenor,Dragonblight,Dragonmaw,Drak'Tharon,Drak'thul,Draka,Drakkari,Dreadmaul,Drenden,Dunemaul,Durotan,Duskwood,EarthenRing,EchoIsles,Eitrigg,Eldre'Thalas,Elune,EmeraldDream,Eonar,Eredar,Executus,Exodar,Farstriders,Feathermoon,Fenris,Firetree,Fizzcrank,Frostmane,Frostmourne,Frostwolf,Galakrond,Gallywix,Garithos,Garona,Garrosh,Ghostlands,Gilneas,Gnomeregan,Goldrinn,Gorefiend,Gorgonnash,Greymane,GrizzlyHills,Gul'dan,Gundrak,Gurubashi,Hakkar,Haomarush,Hellscream,Hydraxis,Hyjal,Icecrown,Illidan,Jaedenar,Jubei'Thos,Kael'thas,Kalecgos,Kargath,Kel'Thuzad,Khadgar,Khaz'goroth,KhazModan,Kil'jaeden,Kilrogg,KirinTor,Korgath,Korialstrasz,KulTiras,LaughingSkull,Lethon,Lightbringer,Lightning'sBlade,Lightninghoof,Llane,Lothar,Madoran,Maelstrom,Magtheridon,Maiev,Mal'Ganis,Malfurion,Malorne,Malygos,Mannoroth,Medivh,Misha,Mok'Nathal,MoonGuard,Moonrunner,Mug'thol,Muradin,Nagrand,Nathrezim,Nazgrel,Nazjatar,Nemesis,Ner'zhul,Nesingwary,Nordrassil,Norgannon,Onyxia,Perenolde,Proudmoore,Quel'Thalas,Quel'dorei,Ragnaros,Ravencrest,Ravenholdt,Rexxar,Rivendare,Runetotem,Sargeras,Saurfang,ScarletCrusade,Scilla,Sen'jin,Sentinels,ShadowCouncil,Shadowmoon,Shadowsong,Shandris,ShatteredHalls,ShatteredHand,Shu'halo,SilverHand,Silvermoon,SistersofElune,Skullcrusher,Skywall,Smolderthorn,Spinebreaker,Spirestone,Staghelm,SteamwheedleCartel,Stonemaul,Stormrage,Stormreaver,Stormscale,Suramar,Tanaris,Terenas,Terokkar,Thaurissan,TheForgottenCoast,TheScryers,TheUnderbog,TheVentureCo,ThoriumBrotherhood,Thrall,Thunderhorn,Thunderlord,Tichondrius,TolBarad,Tortheldrin,Trollbane,Turalyon,TwistingNether,Uldaman,Uldum,Undermine,Ursin,Uther,Vashj,Vek'nilash,Velen,Warsong,Whisperwind,Wildhammer,Windrunner,Winterhoof,WyrmrestAccord,Ysera,Ysondre,Zangarmarsh,Zul'jin,Zuluhed",
	[2] = "가로나,굴단,노르간논,달라란,데스윙,듀로탄,렉사르,말퓨리온,불타는군단,세나리우스,스톰레이지,아즈샤라,알렉스트라자,와일드해머,윈드러너,줄진,하이잘,헬스크림",
	[3] = "Aegwynn,AeriePeak,Agamaggan,Aggra(Português),Aggramar,Ahn'Qiraj,Al'Akir,Alexstrasza,Alleria,Alonsus,Aman'Thul,Ambossar,Anachronos,Anetheron,Antonidas,Anub'arak,Arakarahm,Arathi,Arathor,Archimonde,Area52,ArgentDawn,Arthas,Arygos,Aszune,Auchindoun,AzjolNerub,Azshara,Azuremyst,Baelgun,Balnazzar,Blackhand,Blackmoore,Blackrock,Blade'sEdge,Bladefist,Bloodfeather,Bloodhoof,Bloodscalp,Blutkessel,Boulderfist,BronzeDragonflight,Bronzebeard,BurningBlade,BurningLegion,BurningSteppes,C'Thun,ChamberofAspects,Chantséternels,Cho'gall,Chromaggus,ColinasPardas,ConfrérieduThorium,ConseildesOmbres,Crushridge,CultedelaRivenoire,Daggerspine,Dalaran,Dalvengyr,DarkmoonFaire,Darksorrow,Darkspear,DasKonsortium,DasSyndikat,Deathwing,DefiasBrotherhood,Dentarg,DerMithrilorden,DerRatvonDalaran,DerabyssischeRat,Destromath,Dethecus,DieAldor,DieArguswacht,DieNachtwache,DieSilberneHand,DieTodeskrallen,DieewigeWacht,Doomhammer,Draenor,Dragonblight,Dragonmaw,Drak'thul,Drek'Thar,DunModr,DunMorogh,Dunemaul,Durotan,EarthenRing,Echsenkessel,Eitrigg,Eldre'Thalas,Elune,EmeraldDream,Emeriss,Eonar,Eredar,Executus,Exodar,FestungderStürme,Forscherliga,Frostmane,Frostmourne,Frostwhisper,Frostwolf,Garona,Garrosh,Genjuros,Ghostlands,Gilneas,Gorgonnash,GrimBatol,Gul'dan,Hakkar,Haomarush,Hellfire,Hellscream,Hyjal,Illidan,Jaedenar,Kael'thas,Karazhan,Kargath,Kazzak,Kel'Thuzad,Khadgar,Khaz'goroth,KhazModan,Kil'jaeden,Kilrogg,KirinTor,Kor'gall,Krag'jin,Krasus,KulTiras,KultderVerdammten,LaCroisadeécarlate,LaughingSkull,LesClairvoyants,LesSentinelles,Lightbringer,Lightning'sBlade,Lordaeron,LosErrantes,Lothar,Madmortem,Magtheridon,Mal'Ganis,Malfurion,Malorne,Malygos,Mannoroth,MarécagedeZangar,Mazrigos,Medivh,Minahonda,Moonglade,Mug'thol,Nagrand,Nathrezim,Naxxramas,Nazjatar,Nefarian,Nemesis,Neptulon,Ner'zhul,Nera'thor,Nethersturm,Nordrassil,Norgannon,Nozdormu,Onyxia,Outland,Perenolde,Pozzodell'Eternità,Proudmoore,Quel'Thalas,Ragnaros,Rajaxx,Rashgarroth,Ravencrest,Ravenholdt,Rexxar,Runetotem,Sanguino,Sargeras,Saurfang,ScarshieldLegion,Sen'jin,Shadowsong,ShatteredHalls,ShatteredHand,Shattrath,Shen'dralar,Silvermoon,Sinstralis,Skullcrusher,Spinebreaker,Sporeggar,SteamwheedleCartel,Stormrage,Stormreaver,Stormscale,Sunstrider,Suramar,Sylvanas,Taerar,Talnivarr,TarrenMill,Teldrassil,Templenoir,Terenas,Terokkar,Terrordar,TheMaelstrom,TheSha'tar,TheVentureCo,Theradras,Thrall,Throk'Feroth,Thunderhorn,Tichondrius,Tirion,Todeswache,Trollbane,Turalyon,Twilight'sHammer,TwistingNether,Tyrande,Uldaman,Ulduar,Uldum,Un'Goro,Varimathras,Vashj,Vek'lor,Vek'nilash,Vol'jin,Wildhammer,Wrathbringer,Xavius,Ysera,Ysondre,Zenedar,ZirkeldesCenarius,Zul'jin,Zuluhed,Азурегос,Борейскаятундра,ВечнаяПесня,Галакронд,Голдринн,Гордунни,Гром,Дракономор,Корольлич,ПиратскаяБухта,Подземье,Разувий,Ревущийфьорд,СвежевательДуш,Седогрив,СтражСмерти,Термоштепсель,ТкачСмерти,ЧерныйШрам,Ясеневыйлес",
	[4] = "世界之樹,亞雷戈斯,克羅之刃,冰霜之刺,冰風崗哨,地獄吼,夜空之歌,天空之牆,寒冰皇冠,尖石,屠魔山谷,巨龍之喉,憤怒使者,日落沼澤,暗影之月,水晶之刺,狂熱之刃,眾星之子,米奈希爾,老馬布蘭契,聖光之願,血之谷,語風,銀翼要塞,阿薩斯,雲蛟衛,雷鱗",
}

local realms

-- The names of the realms in the player's region, or nil.
function ns.GetRealms()
	local list = REALMS[GetCurrentRegion()]
	realms = realms or list and { strsplit(",", list) }
	return realms
end
