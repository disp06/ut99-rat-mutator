@echo off
rem Offline Deathmatch on DM-Codex with Rat Mutator v2.
rem Press Feign Death to become a rat. Console: "mutate ratscore 30" to try Behemoth size.
set "UTDIR=D:\SteamLibrary\steamapps\common\Unreal Tournament"
pushd "%UTDIR%\System"
start "" UnrealTournament.exe "DM-Codex?Game=Botpack.DeathMatchPlus?Mutator=RatMutatorV2.RatMutatorV2"
popd
