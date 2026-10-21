//=============================================================================
// RatBiteV2.
//
// The rat's only weapon. Fire = quick bite, AltFire = pounce bite
// (a short forward lunge in the spirit of the Impact Hammer).
// Reach, damage and knockback scale with the rat's size (its DrawScale).
// It has no first-person model and can't be switched away or thrown.
//=============================================================================
class RatBiteV2 extends TournamentWeapon;

var bool     bLocked;     // while true the weapon refuses to be put down
var RatMorphV2 Morph;

var float BiteDamage, BiteRange, BiteMomentum, BiteInterval;
var float LungeSpeed, LungeZ, LungeDamageFactor, LungeInterval;

replication
{
	reliable if ( bNetOwner && (Role == ROLE_Authority) )
		Morph;
}


function SetBiteParams(RatMutatorV2 M)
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
	GotoState('AltFiring');
}

function DoBite(bool bLunge)
{
	local Pawn P;
	local vector X, Y, Z, Dir, Start, End, HitLocation, HitNormal;
	local vector HitLocation2, HitNormal2;
	local Actor Other, Other2;
	local float S, Range, Damage;

	P = Pawn(Owner);
	S = GetRatScale();
	GetAxes(P.ViewRotation, X, Y, Z);

	if ( bLunge )
	{
		Dir = X;
		Dir.Z = 0;
		Dir = Normal(Dir);
		P.AddVelocity(Dir * LungeSpeed * FClamp(Sqrt(S), 0.6, 1.6) + vect(0,0,1) * LungeZ);
	}

	Range = P.CollisionRadius + BiteRange * FMax(S, 0.5);
	if ( bLunge )
		Range *= 1.5;

	// Bite where the rat is looking...
	Start = P.Location + vect(0,0,1) * P.BaseEyeHeight;
	End = Start + Range * X;
	Other = P.TraceShot(HitLocation, HitNormal, End, Start);

	// ...and if that misses, snap straight ahead at body height.
	if ( (Other == None) || (Pawn(Other) == None && !Other.bProjTarget) )
	{
		Dir = X;
		Dir.Z = 0;
		Dir = Normal(Dir);
		Start = P.Location;
		End = Start + Range * Dir;
		Other2 = P.TraceShot(HitLocation2, HitNormal2, End, Start);
		if ( (Pawn(Other2) != None) || (Other == None) )
		{
			Other = Other2;
			HitLocation = HitLocation2;
			HitNormal = HitNormal2;
		}
	}

	if ( Morph != None )
		Morph.PlayBiteAnim(P, bLunge);
	P.MakeNoise(0.3 + 0.3 * S);

	if ( (Other != None) && (Other != Level) && (Mover(Other) == None) && (Other != P) )
	{
		Damage = BiteDamage * FMax(Sqrt(S), 0.4);
		if ( bLunge )
			Damage *= LungeDamageFactor;
		Other.TakeDamage(Max(1, int(Damage)), P, HitLocation, X * BiteMomentum * FMax(S, 0.3), MyDamageType);
		P.PlaySound(Misc1Sound, SLOT_Interact, 1.5 + 0.5 * S, false, 600 + 200 * S, BitePitch(S));
	}
	else if ( Other != None )
	{
		// Gnawing on the scenery.
		P.PlaySound(Misc2Sound, SLOT_Interact, 1.0, false, 500, BitePitch(S));
		Spawn(class'UT_SpriteSmokePuff',,, HitLocation + HitNormal * 4);
	}
	else
		P.PlaySound(FireSound, SLOT_Interact, 1.0 + 0.5 * S, false, 500 + 200 * S, BitePitch(S));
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
	Sleep(BiteInterval);
	Finish();
}

state AltFiring
{
	function Fire(float F) {}
	function AltFire(float F) {}
	function bool PutDown() { return RatPutDown(); }
	function AnimEnd() {}

Begin:
	Sleep(LungeInterval);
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
