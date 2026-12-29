//=============================================================================
// RatRush.
//
// Feign Death turns the player into the custom 3D rat from RatRushArt.u.
// The rat is seen in a forced third-person camera whose distance follows the
// rat's size, and its size and hitbox follow the player's score:
//
//   Score <= 0                       : Mouse     DrawScale 0.3  Collision 6 x 7
//   1 .. StandardMaxScore            : Rat       DrawScale 1.0  Collision 18 x 18
//   StandardMaxScore .. BehemothMinScore : grows frag by frag
//   >= BehemothMinScore              : Behemoth  DrawScale 3.5  Collision 63 x 63
//   above that                       : +BehemothGrowthPerFrag per frag, up to MaxDrawScale
//
// Press Feign Death again (or "mutate rat") to turn back into a human.
// While a rat, the only weapon is the Rat Bite (fire = bite, alt = pounce).
//
// Unreal Tournament v469. Works offline, on listen and on dedicated servers
// (add RatRushArt and RatRush to ServerPackages).
//=============================================================================
class RatRush extends Mutator
	config(RatRush);

// Pre-load the custom asset package.
#exec OBJ LOAD FILE=..\System\RatRushArt.u PACKAGE=RatRushArt

// --- Size brackets (brief v2) -----------------------------------------------
var() config float MouseDrawScale;
var() config float MouseRadius;
var() config float MouseHeight;
var() config float StandardDrawScale;
var() config float StandardRadius;
var() config float StandardHeight;
var() config float BehemothDrawScale;
var() config float BehemothRadius;
var() config float BehemothHeight;
var() config float MaxDrawScale;
var() config float BehemothGrowthPerFrag;
var() config int   StandardMaxScore;
var() config int   BehemothMinScore;

// --- Movement / transformation ---------------------------------------------
var() config float MouseSpeedFactor;
var() config float StandardSpeedFactor;
var() config float BehemothSpeedFactor;
var() config float GrowRate;            // DrawScale units per second
var() config float MorphCooldown;

// --- Model -------------------------------------------------------------------
var() config string RatMeshName;        // LodMesh to use; default LodMesh'RatRushArt.PlayableRat'
var() config float MeshFootOffset;      // feet below the mesh origin at DrawScale 1.0
var() config float EyeHeightAboveFeet;  // rat eye height at DrawScale 1.0

// --- Third-person camera ---------------------------------------------------
var() config float CamDistance;         // distance behind the rat at DrawScale 1.0
var() config float CamMinDistance;
var() config float CamPivotHeight;      // look-at point above the feet at DrawScale 1.0

// --- Rat Bite ----------------------------------------------------------------
var() config float BiteDamage;
var() config float BiteRange;
var() config float BiteMomentum;
var() config float BiteInterval;
var() config float LungeSpeed;
var() config float LungeZ;
var() config float LungeDamageFactor;
var() config float LungeInterval;

var() config bool bAnnounceBrackets;

// --- Runtime -----------------------------------------------------------------
var RatMorphV3 MorphList;
var PlayerPawn CooldownPawn[32];
var float      CooldownTime[32];
var int        CooldownNext;
var bool       bInitialized;

//-----------------------------------------------------------------------------

function PostBeginPlay()
{
	if ( bInitialized )
		return;
	bInitialized = true;
	Super.PostBeginPlay();
	SetTimer(0.4, true);
	log("RatRush: loaded. Feign Death now turns players into rats.");
}

//-----------------------------------------------------------------------------
// Feign Death interception.
//
// ServerFeignDeath() lives in PlayerPawn, which a mutator can't override.
// We let it run, catch the pawn on the server as soon as it is in the
// 'FeigningDeath' state, cancel that and toggle the rat form instead.
//-----------------------------------------------------------------------------

function Tick(float DeltaTime)
{
	local Pawn P;

	for ( P=Level.PawnList; P!=None; P=P.NextPawn )
		if ( (PlayerPawn(P) != None) && P.IsInState('FeigningDeath') )
			HandleFeignDeath(PlayerPawn(P));
}

function HandleFeignDeath(PlayerPawn P)
{
	CancelFeignDeath(P);

	if ( P.Health <= 0 )
		return;

	if ( Level.TimeSeconds - GetLastToggle(P) < MorphCooldown )
	{
		P.ReceiveLocalizedMessage(class'RatMessageV3', 6);
		RaiseWeaponAgain(P);
		return;
	}
	if ( !ToggleRat(P) )
		RaiseWeaponAgain(P);
}

function CancelFeignDeath(PlayerPawn P)
{
	P.GotoState('PlayerWalking');

	// The owning client entered FeigningDeath locally when the key was pressed.
	// ClientReStart is a reliable client call that puts it back into PlayerWalking.
	P.ClientReStart();
	if ( NetConnection(P.Player) != None )
		P.PlayWaiting();
}

// ServerFeignDeath() started putting the weapon away; bring it back up.
function RaiseWeaponAgain(PlayerPawn P)
{
	local Weapon W;

	W = P.PendingWeapon;
	P.PendingWeapon = None;
	if ( (W != None) && (P.Weapon == W) && W.IsInState('DownWeapon') )
		W.BringUp();
	else if ( (P.Weapon != None) && (TournamentPlayer(P) != None) )
		TournamentPlayer(P).UpdateRealWeapon(P.Weapon);
}

//-----------------------------------------------------------------------------
// Toggling.
//-----------------------------------------------------------------------------

// Returns true if the player changed form.
function bool ToggleRat(PlayerPawn P)
{
	local RatMorphV3 M;

	M = FindMorph(P);
	if ( M == None )
		return ( StartRat(P) != None );
	if ( M.bDead )
		return false;

	if ( M.EndMorph(false) )
	{
		SetLastToggle(P);
		P.ReceiveLocalizedMessage(class'RatMessageV3', 4);
		return true;
	}
	P.ReceiveLocalizedMessage(class'RatMessageV3', 5); // no room to stand up
	return false;
}

function RatMorphV3 StartRat(PlayerPawn P)
{
	local RatMorphV3 M;

	if ( (P == None) || (P.Health <= 0) || (P.PlayerReplicationInfo == None) || (FindMorph(P) != None) )
		return None;

	M = Spawn(class'RatMorphV3', P,, P.Location, P.Rotation);
	if ( M == None )
		return None;

	M.NextMorph = MorphList;
	MorphList = M;
	if ( !M.Setup(self) )
	{
		M.Destroy();
		return None;
	}
	SetLastToggle(P);
	return M;
}

function RatMorphV3 FindMorph(Pawn P)
{
	local RatMorphV3 M;

	for ( M=MorphList; M!=None; M=M.NextMorph )
		if ( (M.Owner == P) && !M.bDeleteMe && !M.bEnded )
			return M;
	return None;
}

function RemoveMorph(RatMorphV3 Dead)
{
	local RatMorphV3 M;

	if ( MorphList == Dead )
	{
		MorphList = Dead.NextMorph;
		return;
	}
	for ( M=MorphList; M!=None; M=M.NextMorph )
		if ( M.NextMorph == Dead )
		{
			M.NextMorph = Dead.NextMorph;
			return;
		}
}

//-----------------------------------------------------------------------------
// Scale evaluation (Timer, every 0.4 seconds).
//-----------------------------------------------------------------------------

function Timer()
{
	local Pawn P;

	for ( P=Level.PawnList; P!=None; P=P.NextPawn )
		if ( P.IsA('PlayerPawn') )
			ApplyDynamicRatBounds(PlayerPawn(P));
}

function ApplyDynamicRatBounds(PlayerPawn P)
{
	local RatMorphV3 M;

	M = FindMorph(P);
	if ( (M == None) || M.bDead || (P.PlayerReplicationInfo == None) )
		return;
	M.SetTargetScale(ScoreToScale(P.PlayerReplicationInfo.Score));
}

function float ScoreToScale(float Score)
{
	if ( Score <= 0 )
		return MouseDrawScale;
	if ( Score <= StandardMaxScore )
		return StandardDrawScale;
	if ( Score < BehemothMinScore )
		return StandardDrawScale + (BehemothDrawScale - StandardDrawScale)
			* (Score - StandardMaxScore) / FMax(1, BehemothMinScore - StandardMaxScore);
	return FMin(MaxDrawScale, BehemothDrawScale + (Score - BehemothMinScore) * BehemothGrowthPerFrag);
}

// 0 = mouse, 1 = rat, 2 = growing, 3 = behemoth
function int ScoreToBracket(float Score)
{
	if ( Score <= 0 )
		return 0;
	if ( Score <= StandardMaxScore )
		return 1;
	if ( Score < BehemothMinScore )
		return 2;
	return 3;
}

// Collision cylinder for a DrawScale: straight lines through the three
// bracket values from the brief, extended proportionally past the Behemoth.
function GetCollision(float S, out float Radius, out float Height)
{
	local float A;

	if ( S <= MouseDrawScale )
	{
		Radius = MouseRadius * S / MouseDrawScale;
		Height = MouseHeight * S / MouseDrawScale;
	}
	else if ( S <= StandardDrawScale )
	{
		A = (S - MouseDrawScale) / FMax(0.01, StandardDrawScale - MouseDrawScale);
		Radius = MouseRadius + (StandardRadius - MouseRadius) * A;
		Height = MouseHeight + (StandardHeight - MouseHeight) * A;
	}
	else if ( S <= BehemothDrawScale )
	{
		A = (S - StandardDrawScale) / FMax(0.01, BehemothDrawScale - StandardDrawScale);
		Radius = StandardRadius + (BehemothRadius - StandardRadius) * A;
		Height = StandardHeight + (BehemothHeight - StandardHeight) * A;
	}
	else
	{
		Radius = BehemothRadius * S / BehemothDrawScale;
		Height = BehemothHeight * S / BehemothDrawScale;
	}
}

function float SpeedFactorFor(float S)
{
	if ( S <= MouseDrawScale )
		return MouseSpeedFactor;
	if ( S <= StandardDrawScale )
		return MouseSpeedFactor + (StandardSpeedFactor - MouseSpeedFactor) * (S - MouseDrawScale) / FMax(0.01, StandardDrawScale - MouseDrawScale);
	if ( S <= BehemothDrawScale )
		return StandardSpeedFactor + (BehemothSpeedFactor - StandardSpeedFactor) * (S - StandardDrawScale) / FMax(0.01, BehemothDrawScale - StandardDrawScale);
	return BehemothSpeedFactor;
}

function Mesh GetRatMesh()
{
	local Mesh M;

	if ( RatMeshName != "" )
		M = Mesh(DynamicLoadObject(RatMeshName, class'Mesh', true));
	if ( M == None )
		M = LodMesh'RatRushArt.PlayableRat';
	return M;
}

//-----------------------------------------------------------------------------
// Resize a pawn's collision cylinder, keeping its feet on the floor.
// Fails (and reverts) if the new cylinder doesn't fit at that spot.
//-----------------------------------------------------------------------------

static function bool ResizePawn(Pawn P, float NewRadius, float NewHeight, optional bool bForce)
{
	local float OldRadius, OldHeight;
	local vector OldLocation, NewLocation;

	OldRadius = P.CollisionRadius;
	OldHeight = P.CollisionHeight;
	if ( (Abs(NewRadius - OldRadius) < 0.01) && (Abs(NewHeight - OldHeight) < 0.01) )
		return true;

	OldLocation = P.Location;
	NewLocation = OldLocation;
	NewLocation.Z += NewHeight - OldHeight;

	P.SetCollisionSize(NewRadius, NewHeight);
	if ( P.SetLocation(NewLocation) || bForce )
		return true;

	P.SetCollisionSize(OldRadius, OldHeight);
	P.SetLocation(OldLocation);
	return false;
}

//-----------------------------------------------------------------------------
// Cooldown bookkeeping.
//-----------------------------------------------------------------------------

function float GetLastToggle(PlayerPawn P)
{
	local int i;

	for ( i=0; i<32; i++ )
		if ( CooldownPawn[i] == P )
			return CooldownTime[i];
	return -1000;
}

function SetLastToggle(PlayerPawn P)
{
	local int i;

	for ( i=0; i<32; i++ )
		if ( CooldownPawn[i] == P )
		{
			CooldownTime[i] = Level.TimeSeconds;
			return;
		}
	CooldownPawn[CooldownNext] = P;
	CooldownTime[CooldownNext] = Level.TimeSeconds;
	CooldownNext = (CooldownNext + 1) % 32;
}

//-----------------------------------------------------------------------------
// Mutator hooks.
//-----------------------------------------------------------------------------

// A rat dies as a rat: it plays RatDie and leaves a rat corpse.
function bool PreventDeath(Pawn Killed, Pawn Killer, name damageType, vector HitLocation)
{
	local RatMorphV3 M;

	if ( (NextMutator != None) && NextMutator.PreventDeath(Killed, Killer, damageType, HitLocation) )
		return true;

	M = FindMorph(Killed);
	if ( (M != None) && !M.bDead )
		M.RatDied();
	return false;
}

// Every (re)spawn starts human.
function ModifyPlayer(Pawn Other)
{
	local RatMorphV3 M;

	M = FindMorph(Other);
	if ( M != None )
		M.EndMorph(true);
	class'RatMorphV3'.static.RestorePawnSounds(Other);
	if ( PlayerPawn(Other) != None )
		PlayerPawn(Other).CarcassType = PlayerPawn(Other).Default.CarcassType;

	Super.ModifyPlayer(Other);
}

// Console: "mutate rat" toggles, "mutate ratinfo" shows size,
// "mutate ratscore N" sets your score (offline or admin; for testing).
function Mutate(string MutateString, PlayerPawn Sender)
{
	local RatMorphV3 M;

	if (Sender != None && MutateString ~= "ratsweep")
    {
        M = FindMorph(Sender);
        if (M != None && !M.bDead && M.Bite != None)
            M.Bite.TailSweep(Sender);
        else
            Sender.ClientMessage("Morph into a rat first.");
    }
    else if (Sender != None && MutateString ~= "rathunt")
    {
        M = FindMorph(Sender);
        if (M != None && M.Bite != None)
            Sender.ClientMessage("Bite hits" @ M.Bite.HitCount @ "kills" @ M.Bite.Hunts @ "charge" @ M.RushCharge @ M.ScentText);
    }
    else if ( (Sender != None) && (Caps(MutateString) == "RAT") )
	{
		if ( (Sender.Health > 0) && !Sender.IsA('Spectator') && (Sender.PlayerReplicationInfo != None)
			&& !Sender.PlayerReplicationInfo.bIsSpectator )
		{
			if ( Level.TimeSeconds - GetLastToggle(Sender) < MorphCooldown )
				Sender.ReceiveLocalizedMessage(class'RatMessageV3', 6);
			else if ( !Sender.IsInState('PlayerWalking') && !Sender.IsInState('PlayerSwimming') )
				Sender.ClientMessage("RatRush: you can only change form while walking or swimming.");
			else
				ToggleRat(Sender);
		}
	}
	else if ( (Sender != None) && (Caps(Left(MutateString, 9)) == "RATSCORE ")
		&& ((Level.NetMode == NM_Standalone) || Sender.bAdmin) )
	{
		Sender.PlayerReplicationInfo.Score = float(Mid(MutateString, 9));
		Sender.ClientMessage("RatRush: score set to"@int(Sender.PlayerReplicationInfo.Score));
	}
	else if ( (Sender != None) && (Caps(MutateString) == "RATINFO") )
	{
		M = FindMorph(Sender);
		if ( M == None )
			Sender.ClientMessage("RatRush: you are human. Score"@int(Sender.PlayerReplicationInfo.Score)
				@"would make you DrawScale"@ScoreToScale(Sender.PlayerReplicationInfo.Score));
		else
			Sender.ClientMessage("RatRush: DrawScale"@Sender.DrawScale@"target"@M.TargetScale
				@"collision"@Sender.CollisionRadius$"x"$Sender.CollisionHeight@"speed"@Sender.GroundSpeed);
	}

	Super.Mutate(MutateString, Sender);
}

defaultproperties
{
	MouseDrawScale=0.300000
	MouseRadius=6.000000
	MouseHeight=7.000000
	StandardDrawScale=1.000000
	StandardRadius=18.000000
	StandardHeight=18.000000
	BehemothDrawScale=3.500000
	BehemothRadius=63.000000
	BehemothHeight=63.000000
	MaxDrawScale=4.000000
	BehemothGrowthPerFrag=0.050000
	StandardMaxScore=15
	BehemothMinScore=30
	MouseSpeedFactor=1.150000
	StandardSpeedFactor=1.000000
	BehemothSpeedFactor=0.800000
	GrowRate=1.000000
	MorphCooldown=1.500000
	RatMeshName="RatRushArt.PlayableRat"
	MeshFootOffset=36.000000
	EyeHeightAboveFeet=18.000000
	CamDistance=110.000000
	CamMinDistance=45.000000
	CamPivotHeight=24.000000
	BiteDamage=30.000000
	BiteRange=48.000000
	BiteMomentum=20000.000000
	BiteInterval=0.370000
	LungeSpeed=680.000000
	LungeZ=180.000000
	LungeDamageFactor=1.500000
	LungeInterval=1.100000
	bAnnounceBrackets=True
}
