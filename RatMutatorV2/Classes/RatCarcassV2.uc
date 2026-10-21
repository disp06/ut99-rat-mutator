//=============================================================================
// RatCarcassV2.
//
// Corpse left by a rat. It copies the rat model, size and RatDie pose from
// the player (UTHumanCarcass.InitFor), and when it is blown apart it bursts
// into blood instead of human body parts.
//=============================================================================
class RatCarcassV2 extends UTHumanCarcass;

#exec OBJ LOAD FILE=..\System\CustomRatPkg.u PACKAGE=CustomRatPkg

function CreateReplacement();

function ChunkUp(int Damage)
{
	local UT_BloodBurst B;

	if ( bPermanent )
		return;
	B = Spawn(class'UT_BloodBurst',,, Location);
	if ( B != None )
		B.DrawScale = 0.15 * FMax(0.5, DrawScale);
	Spawn(class'UT_BigBloodHit',,, Location, rot(16384,0,0));
	PlaySound(Sound'UnrealShare.Rabbit.CallBn', SLOT_Pain, 2.0, false, 800, FClamp(0.7 / Sqrt(FMax(DrawScale, 0.1)), 0.4, 1.4));
	SetPhysics(PHYS_None);
	bHidden = true;
	SetCollision(false, false, false);
	bProjTarget = false;
	Destroy();
}

defaultproperties
{
	MasterReplacement=None
	Mesh=LodMesh'CustomRatPkg.PlayableRat'
	AnimSequence=RatDie
}
