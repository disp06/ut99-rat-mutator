//=============================================================================
// RatBiteV3.
//
// The rat's only weapon. Fire = quick bite, AltFire = pounce bite
// (a short forward lunge in the spirit of the Impact Hammer).
// Reach, damage and knockback scale with the rat's size (its DrawScale).
// It has no first-person model and can't be switched away or thrown.
//=============================================================================
class RatBiteV3 extends TournamentWeapon;

var bool     bLocked;     // while true the weapon refuses to be put down
var RatMorphV3 Morph;

var float BiteDamage, BiteRange, BiteMomentum, BiteInterval;
var float LungeSpeed, LungeZ, LungeDamageFactor, LungeInterval;

// Sweep the lunge over time. One committed pounce can hit at most once.
var float HuntUntil, NextProbe, ComboUntil, RageUntil, SweepReady, NextScent;
var int ChainHits, Charges, Hunts, HitCount;
var vector LaunchDir;
var bool bHunting;
var string Trail;

var float LeapReady;
replication
{
	reliable if ( bNetOwner && (Role == ROLE_Authority) )
		Morph;
}


function SetBiteParams(RatRush M)
{
	BiteDamage = M.BiteDamage;
	BiteRange = M.BiteRange;
	BiteMomentum = M.BiteMomentum;
	BiteInterval = M.BiteInterval;
	LungeSpeed = M.LungeSpeed;
	LungeZ = M.LungeZ;
	LungeDamageFactor = M.LungeDamageFactor;
	LungeInterval = M.LungeInterval;
}

function float GetRatScale()
{
	if ( Owner != None )
		return FMax(Owner.DrawScale, 0.1);
	return 1.0;
}

//-----------------------------------------------------------------------------
// No visuals: nothing in first person, no third-person model.
//-----------------------------------------------------------------------------

simulated event RenderOverlays(Canvas Canvas);
simulated function PlaySelect()
{
	bForceFire = false;
	bForceAltFire = false;
	bCanClientFire = false;
}
simulated function TweenDown();
simulated function PlayIdleAnim();
simulated function TweenToStill();
simulated function PlayFiring();
simulated function PlayAltFiring();

//-----------------------------------------------------------------------------
// Locked: can't be put away, thrown or switched from.
//-----------------------------------------------------------------------------

function bool RatPutDown()
{
	if ( bLocked )
	{
		if ( Pawn(Owner) != None )
			Pawn(Owner).PendingWeapon = None;
		return false;
	}
	GotoState('DownWeapon');
	return true;
}

function bool PutDown()
{
	return RatPutDown();
}

function DropFrom(vector StartLocation)
{
	Destroy(); // never becomes a pickup
}

function float RateSelf(out int bUseAltMode)
{
	bUseAltMode = 0;
	return 0.1;
}

//-----------------------------------------------------------------------------
// Firing.
//-----------------------------------------------------------------------------

simulated function bool ClientFire(float Value)
{
	ShakeOwner(0.08, 60, 2);
	ClientBiteAnim(false);
	return true;
}

simulated function bool ClientAltFire(float Value)
{
	ShakeOwner(0.12, 120, 4);
	ClientBiteAnim(true);
	return true;
}

// The owning client animates its own pawn; everybody else gets it from the server.
simulated function ClientBiteAnim(bool bLunge)
{
	if ( (Role < ROLE_Authority) && (Morph != None) )
		Morph.PlayBiteAnim(Pawn(Owner), bLunge);
}

simulated function ShakeOwner(float Time, float Mag, float Vert)
{
	local PlayerPawn PP;

	PP = PlayerPawn(Owner);
	if ( (PP != None) && ((Level.NetMode == NM_Standalone) || ((PP.Player != None) && PP.Player.IsA('ViewPort'))) )
		PP.ShakeView(Time, Mag, Vert);
}

function Fire(float Value)
{
	if ( Pawn(Owner) == None )
		return;
	bPointing = true;
	bCanClientFire = true;
	ClientFire(Value);
	DoBite(false);
	GotoState('NormalFire');
}

function AltFire(float Value)
{
	if ( Pawn(Owner) == None )
		return;
	bPointing = true;
	bCanClientFire = true;
	ClientAltFire(Value);
	DoBite(true);
    LeapReady = Level.TimeSeconds + AttackDelay(true);
	GotoState('AltFiring');
}

function bool CanHunt(Pawn P, Pawn Q)
{
    return P != None && Q != None && Q != P && Q.Health > 0 && !Q.bDeleteMe
        && Q.bIsPlayer && Q.PlayerReplicationInfo != None && P.PlayerReplicationInfo != None
        && !Q.PlayerReplicationInfo.bIsSpectator && !Q.PlayerReplicationInfo.bWaitingPlayer
        && (!Level.Game.bTeamGame || P.PlayerReplicationInfo.Team != Q.PlayerReplicationInfo.Team);
}

function bool InRage()
{
    return Level.TimeSeconds < RageUntil;
}

function float AttackDelay(bool bLeap)
{
    local float D;
    D = BiteInterval;
    if (bLeap)
        D = LungeInterval;
    if (InRage())
        D *= 0.68;
    return FMax(0.20,D);
}

function RewardHit(Pawn P, Pawn Q, bool bLeap, bool bFinisher)
{
    local int Bonus;
    HitCount++;
    ChainHits++;
    ComboUntil = Level.TimeSeconds + 1.65;
    Bonus = 1;
    if (bLeap)
        Bonus++;
    if (bFinisher)
    {
        ChainHits = 0;
        P.ClientMessage("RAT RUSH  /  Crusher!");
    }
    if (Q.Health <= 0)
    {
        Hunts++;
        Bonus++;
        if (P.Health < 100)
            P.Health = Min(100,P.Health + 15);
        P.ClientMessage("RAT RUSH  /  Feast!  Kills" @ Hunts);
    }
    if (!InRage())
    {
        Charges += Bonus;
        if (Charges >= 5)
        {
            Charges = 0;
            RageUntil = Level.TimeSeconds + 6;
            P.ClientMessage("FRENZY  /  Six seconds of speed and rapid bites!");
            P.PlaySound(AltFireSound,SLOT_Misc,2.0,false,900,0.65);
        }
    }
}

function bool TryStrike(Pawn P, Actor Victim, vector Point, vector Dir, bool bLeap)
{
    local Pawn Q;
    local float Power, Push, S;
    local int Before;
    local bool bFinisher;
    Q = Pawn(Victim);
    if (Victim == None || Victim == Level || Victim == P || Mover(Victim) != None)
        return false;
    if (Q != None && Q.bIsPlayer && !CanHunt(P,Q))
        return false;
    if (Q == None && !Victim.bProjTarget)
        return false;
    bHunting = false;
    S = GetRatScale();
    Power = BiteDamage * FMax(Sqrt(S),0.60);
    Push = BiteMomentum * FMax(S,0.35);
    if (bLeap)
        Power *= LungeDamageFactor;
    if (Level.TimeSeconds > ComboUntil)
        ChainHits = 0;
    bFinisher = ChainHits == 2 && CanHunt(P,Q);
    if (bFinisher)
    {
        Power *= 1.5;
        Push *= 1.7;
    }
    if (Q != None)
        Before = Q.Health;
    Victim.TakeDamage(Max(1,int(Power)),P,Point,Dir*Push,MyDamageType);
    if (P == None || P.Health <= 0 || bDeleteMe)
        return true;
    if (Q != None && Q.bIsPlayer && Q.Health < Before)
        RewardHit(P,Q,bLeap,bFinisher);
    P.PlaySound(Misc1Sound,SLOT_Interact,1.5,false,800,BitePitch(S));
    return true;
}

// A short forward cone supplements the precise ray at cylinder contact.
// Restrict both vertical reach and visibility so a floor or wall blocks bites.
function bool CloseStrike(Pawn P, vector Dir, bool bLeap)
{
    local Pawn Q, Best;
    local vector D, Flat, Aim;
    local float R, Dist, Nearest;
    R = P.CollisionRadius + BiteRange * FMax(0.65,GetRatScale());
    if (bLeap)
        R += 15;
    Nearest = 100000;
    Aim = Dir;
    Aim.Z = 0;
    Aim = Normal(Aim);
    for (Q=Level.PawnList; Q!=None; Q=Q.NextPawn)
        if (CanHunt(P,Q))
        {
            D = Q.Location-P.Location;
            Flat = D;
            Flat.Z = 0;
            Dist = VSize(Flat);
            if (Dist < Nearest && Dist <= R+Q.CollisionRadius &&
                Abs(D.Z) < P.CollisionHeight+Q.CollisionHeight+12 &&
                (Normal(Flat) dot Aim) >= 0.52 && FastTrace(Q.Location,P.Location))
            {
                Best = Q;
                Nearest = Dist;
            }
        }
    if (Best == None)
        return false;
    return TryStrike(P,Best,Best.Location,Normal(Best.Location-P.Location),bLeap);
}

function DoBite(bool bLunge)
{
    local Pawn P;
    local vector X,Y,Z,Start,Point,HitNormal;
    local Actor Victim;
    local float S;
    P = Pawn(Owner);
    S = GetRatScale();
    GetAxes(P.ViewRotation,X,Y,Z);
    if (Morph != None)
        Morph.PlayBiteAnim(P,bLunge);
    P.MakeNoise(0.3+0.3*S);
    if (bLunge)
    {
        LaunchDir = X;
        LaunchDir.Z = 0;
        LaunchDir = Normal(LaunchDir);
        P.AddVelocity(LaunchDir*LungeSpeed*FClamp(Sqrt(S),0.78,1.5)+vect(0,0,1)*LungeZ);
        HuntUntil = Level.TimeSeconds + FMin(0.42,AttackDelay(true));
        NextProbe = Level.TimeSeconds + 0.025;
        bHunting = true;
    }
    Start = P.Location + vect(0,0,1)*P.BaseEyeHeight;
    Victim = P.TraceShot(Point,HitNormal,Start+X*(P.CollisionRadius+BiteRange*FMax(S,0.65)),Start);
    if (TryStrike(P,Victim,Point,X,bLunge) || CloseStrike(P,X,bLunge))
        return;
    if (Victim != None && !bLunge)
    {
        P.PlaySound(Misc2Sound,SLOT_Interact,1,false,500,BitePitch(S));
        Spawn(class'UT_SpriteSmokePuff',,, Point+HitNormal*4);
    }
    else
        P.PlaySound(FireSound,SLOT_Interact,1,false,600,BitePitch(S));
}

function TailSweep(Pawn P)
{
    local Pawn Q, After;
    local vector D;
    local int I;
    local rotator Ring;
    local float Radius;
    if (P == None || Owner != P || P.Health <= 0 || P.Weapon != self ||
        Level.TimeSeconds < SweepReady || Level.Game.bGameEnded)
        return;
    if (Charges < 2)
    {
        P.ClientMessage("Tail sweep needs 2 charges. Land a pounce or two bites.");
        SweepReady = Level.TimeSeconds+0.6;
        return;
    }
    Charges -= 2;
    SweepReady = Level.TimeSeconds+1.5;
    Radius = 150 + P.CollisionRadius;
    for (I=0; I<10; I++)
    {
        Ring.Yaw = I*6554;
        D = vector(Ring);
        if (FastTrace(P.Location+D*Radius,P.Location))
            Spawn(class'UT_SpriteSmokePuff',,,P.Location+D*Radius);
    }
    P.PlaySound(Misc2Sound,SLOT_Interact,2,false,900,0.75);
    for (Q=Level.PawnList; Q!=None; Q=After)
    {
        After = Q.NextPawn;
        if (CanHunt(P,Q) && VSize(Q.Location-P.Location) <= Radius+Q.CollisionRadius
            && FastTrace(Q.Location,P.Location))
        {
            D = Normal(Q.Location-P.Location);
            D.Z = 0.55;
            Q.TakeDamage(24,P,Q.Location,D*65000,'TailSweep');
            if (P.Health <= 0 || bDeleteMe)
                return;
        }
    }
}

function UpdateTrail(Pawn P)
{
    local Pawn Q, Best;
    local vector X,Y,Z,D;
    local float Nearest, Dist;
    local string Way;
    Nearest = 1500;
    Trail = "No blood scent";
    for (Q=Level.PawnList; Q!=None; Q=Q.NextPawn)
        if (CanHunt(P,Q) && Q.Health <= 50)
        {
            Dist = VSize(Q.Location-P.Location);
            if (Dist < Nearest)
            {
                Best = Q;
                Nearest = Dist;
            }
        }
    if (Best == None)
        return;
    GetAxes(P.ViewRotation,X,Y,Z);
    D = Normal(Best.Location-P.Location);
    if ((D dot X) > 0.70)
        Way = "AHEAD";
    else if ((D dot X) < -0.70)
        Way = "BEHIND";
    else if ((D dot Y) > 0)
        Way = "RIGHT";
    else
        Way = "LEFT";
    if (D.Z > 0.45)
        Way = Way @ "UP";
    if (D.Z < -0.45)
        Way = Way @ "DOWN";
    Trail = "Blood scent" @ Way @ (100*int(Nearest/100)) $ "u";
}

function HuntTick(Pawn P)
{
    if (Level.Game.bGameEnded)
        return;
    if (bHunting && Level.TimeSeconds > HuntUntil)
        bHunting = false;
    if (bHunting && Level.TimeSeconds >= NextProbe)
    {
        NextProbe = Level.TimeSeconds + 0.025;
        CloseStrike(P,LaunchDir,true);
    }
    if (bDeleteMe || P.Health <= 0)
        return;
    if (Level.TimeSeconds >= NextScent)
    {
        NextScent = Level.TimeSeconds+0.4;
        UpdateTrail(P);
    }
    if (Level.TimeSeconds > ComboUntil)
        ChainHits = 0;
    if (Morph == None)
        return;
    Morph.RushCharge = Charges;
    Morph.RushCombo = ChainHits;
    Morph.ScentText = Trail;
    Morph.RageSeconds = Max(0,int(RageUntil-Level.TimeSeconds+0.99));
    Morph.LeapSeconds = Max(0,int(LeapReady-Level.TimeSeconds+0.99));
}
function float BitePitch(float S)
{
	return FClamp(1.0 / Sqrt(FMax(S, 0.1)), 0.5, 1.6);
}

//-----------------------------------------------------------------------------
// States. All timing is timer based, since the weapon has no animations.
//-----------------------------------------------------------------------------

state NormalFire
{
	function Fire(float F) {}
	function AltFire(float F) {}
	function bool PutDown() { return RatPutDown(); }
	function AnimEnd() {}

Begin:
	Sleep(AttackDelay(false));
	Finish();
}

state AltFiring
{
	function Fire(float F) {}
	function AltFire(float F) {}
	function bool PutDown() { return RatPutDown(); }
	function AnimEnd() {}

Begin:
	Sleep(AttackDelay(true));
	Finish();
}

state Idle
{
	function bool PutDown() { return RatPutDown(); }
}

state Active
{
	function bool PutDown() { return RatPutDown(); }
}

defaultproperties
{
	bLocked=True
	BiteDamage=30.000000
	BiteRange=40.000000
	BiteMomentum=20000.000000
	BiteInterval=0.450000
	LungeSpeed=550.000000
	LungeZ=180.000000
	LungeDamageFactor=1.500000
	LungeInterval=1.100000
	WeaponDescription="Classification: Teeth. Primary Fire: a quick bite. Secondary Fire: pounce forward and bite. Bigger rats bite harder and reach further."
	bCanThrow=False
	bMeleeWeapon=True
	bInstantHit=True
	bAltInstantHit=True
	bOwnsCrosshair=False
	AIRating=0.100000
	RefireRate=1.000000
	AltRefireRate=1.000000
	MyDamageType=RatBite
	AltDamageType=RatBite
	DeathMessage="%o was gnawed to death by %k."
	FireSound=Sound'UnrealI.Pupae.bite1pp'
	AltFireSound=Sound'UnrealI.Pupae.bite1pp'
	Misc1Sound=Sound'UnrealShare.Razorfish.chomp1fs'
	Misc2Sound=Sound'UnrealShare.Slith.scratch1sl'
	NameColor=(R=200,G=140,B=90)
	AutoSwitchPriority=0
	InventoryGroup=1
	PickupMessage=""
	ItemName="Rat Bite"
	RespawnTime=0.000000
	StatusIcon=Texture'Botpack.Icons.UseHammer'
	Icon=Texture'Botpack.Icons.UseHammer'
	PlayerViewMesh=None
	PickupViewMesh=None
	ThirdPersonMesh=None
	Mesh=None
	DrawType=DT_None
	bRotatingPickup=False
	bGameRelevant=True
	bAmbientGlow=False
	AmbientGlow=0
}
