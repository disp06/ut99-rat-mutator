//=============================================================================
// RatMorphV3.
//
// One per transformed player, owned by the player's pawn. It is the
// "RatMorphState" of the brief: a mutator can't add states to PlayerPawn,
// so the state lives here and drives the pawn.
//
// Server: swaps the pawn's mesh to the rat, sets DrawScale / collision /
// speed from the score, locks the Rat Bite weapon, forces the third-person
// camera and plays the rat animations.
// Clients: keep the camera height, footsteps and sounds in sync locally.
//=============================================================================
class RatMorphV3 extends Actor;

// --- Replicated --------------------------------------------------------------
var float     RatScale;
var bool      bDead;
var RatCamV3  Cam;
var float     EyeAboveFeet;

// --- Server ------------------------------------------------------------------
var RatRush RatMut;
var RatMorphV3   NextMorph;
var RatBiteV3    Bite;
var Mesh         RatMesh;
var Weapon       SavedWeapon;
var Mesh         SavedMesh;
var Texture      SavedSkin;
var float        SavedDrawScale;
var vector       SavedPrePivot;
var float        SavedRadius, SavedHeight;
var float        SavedGroundSpeed;
var byte         SavedVisibility;
var bool         SavedBehindView;
var float        TargetScale;
var float        NextResizeTry;
var int          LastBracket;
var float        NextSqueakTime;
var float        BlockedTime;
var float        ShakeStepDist;
var bool         bEnded;

// --- Client / shared --------------------------------------------------------
var float BiteAnimEnd;
var bool  bClientInit;
var Pawn  ClientPawn;

var Sound SqueakSound;
var Sound RatStepSound;
var Sound BehemothStepSound;

var int RushCharge, RushCombo, RageSeconds, LeapSeconds;
var string ScentText;
var bool bHasPanel, bRunningHot;

replication
{
    reliable if (Role == ROLE_Authority && bNetOwner)
        RushCharge, RushCombo, RageSeconds, LeapSeconds, ScentText;
	unreliable if ( Role == ROLE_Authority )
		RatScale;
	reliable if ( Role == ROLE_Authority )
		bDead, Cam, EyeAboveFeet;
}

//=============================================================================
// Setup / teardown (server)
//=============================================================================

function bool Setup(RatRush M)
{
	local PlayerPawn P;
	local float StartScale, R, H;
	local rotator NewRot;

	RatMut = M;
	P = PlayerPawn(Owner);
	if ( P == None )
		return false;

	RatMesh = M.GetRatMesh();
	EyeAboveFeet = M.EyeHeightAboveFeet;

	SavedMesh = P.Mesh;
	SavedSkin = P.Skin;
	SavedDrawScale = P.DrawScale;
	SavedPrePivot = P.PrePivot;
	SavedRadius = P.CollisionRadius;
	SavedHeight = P.CollisionHeight;
	SavedGroundSpeed = P.GroundSpeed;
	SavedVisibility = P.Visibility;
	SavedBehindView = P.bBehindView;

	// 1. Swap the human model for the rat.
	P.Mesh = RatMesh;
	P.Skin = None;

	// Start no bigger than the human cylinder (always fits), then grow.
	TargetScale = M.ScoreToScale(P.PlayerReplicationInfo.Score);
	StartScale = TargetScale;
	M.GetCollision(StartScale, R, H);
	while ( (StartScale > M.MouseDrawScale) && ((R > SavedRadius) || (H > SavedHeight)) )
	{
		StartScale = FMax(M.MouseDrawScale, StartScale - 0.1);
		M.GetCollision(StartScale, R, H);
	}
	ApplyScale(StartScale, true);

	P.CarcassType = class'RatCarcassV3';
	SetRatSounds(P);
	GiveBite(P);

	// 2. Force the third-person camera.
	Cam = Spawn(class'RatCamV3', P,, P.Location, P.Rotation);
	if ( Cam != None )
	{
		Cam.Morph = self;
		Cam.SetCamParams(M.CamDistance, M.CamMinDistance, M.CamPivotHeight, M.MeshFootOffset);
		Cam.UpdateCamera();
	}
	ForceView(P);

	// 3. Level the view and start idling.
	NewRot = P.Rotation;
	NewRot.Pitch = 0;
	NewRot.Roll = 0;
	P.ViewRotation = NewRot;
	P.ClientSetRotation(NewRot);
	P.LoopAnim('RatIdle', 1.0, 0.2);

	LastBracket = M.ScoreToBracket(P.PlayerReplicationInfo.Score);
	P.ReceiveLocalizedMessage(class'RatMessageV3', LastBracket);
	P.PlaySound(SqueakSound, SLOT_Misc, 2.0, false, 800, SqueakPitch());
	Spawn(class'UT_SpriteSmokePuff',,, P.Location);
	GotoState('RatMorphState');
	return true;
}

function ForceView(PlayerPawn P)
{
	if ( Cam == None )
		return;
	if ( P.ViewTarget != Cam )
		P.ViewTarget = Cam;
	if ( !P.bBehindView )
		P.bBehindView = true;
}

function RestoreView(PlayerPawn P)
{
	if ( P == None )
		return;
	if ( (P.ViewTarget == Cam) || (P.ViewTarget == None) )
		P.ViewTarget = None;
	P.bBehindView = SavedBehindView;
	if ( Cam != None )
	{
		Cam.Destroy();
		Cam = None;
	}
}

// Turn back into a human. bForce (death / respawn) never fails.
function bool EndMorph(bool bForce)
{
	local PlayerPawn P;

	if ( bEnded )
		return true;
	P = PlayerPawn(Owner);

	if ( (P != None) && !P.bDeleteMe )
	{
		if ( !class'RatRush'.static.ResizePawn(P, SavedRadius, SavedHeight, bForce) )
			return false;

		P.Mesh = SavedMesh;
		P.Skin = SavedSkin;
		P.DrawScale = SavedDrawScale;
		P.PrePivot = SavedPrePivot;
		P.GroundSpeed = SavedGroundSpeed;
		P.Visibility = SavedVisibility;
		P.BaseEyeHeight = P.Default.BaseEyeHeight;
		P.EyeHeight = P.BaseEyeHeight;
		P.CarcassType = P.Default.CarcassType;
		RestorePawnSounds(P);
		if ( !bDead )
		{
			RestoreView(P);
			RestoreWeapon(P, false);
			if ( P.Health > 0 )
			{
				P.PlayWaiting();
				P.ClientReStart(); // puts the owning client's animation and eye height back to human
				if ( !bForce )
					Spawn(class'UT_SpriteSmokePuff',,, P.Location);
			}
		}
	}
	bEnded = true;
	Destroy();
	return true;
}

// Called from RatRush.PreventDeath, before the death is processed.
// The rat keeps its model, so the death animation and the corpse are a rat.
function RatDied()
{
	local PlayerPawn P;
	local TournamentPlayer TP;
	local int i;

	P = PlayerPawn(Owner);
	if ( P == None )
		return;

	bDead = true;
	RestoreView(P);
	RestoreWeapon(P, true);
	P.CarcassType = class'RatCarcassV3';
	P.PlaySound(SqueakSound, SLOT_Pain, 3.0, false, 1200, 0.7 * SqueakPitch());

	// No human death scream from a rat. ModifyPlayer restores the sounds on respawn.
	TP = TournamentPlayer(P);
	if ( TP != None )
		for ( i=0; i<6; i++ )
			TP.Deaths[i] = None;
	P.Die = None;
	GotoState('DeadRat');
}

simulated function Destroyed()
{
	local Pawn P;

	P = Pawn(Owner);
	if ( (P == None) && bClientInit )
		P = ClientPawn;

	if ( (P != None) && !P.bDeleteMe && (Role < ROLE_Authority) )
	{
		RestorePawnSounds(P);
		if ( IsLocalViewer(P) && (P.Health > 0) )
		{
			P.BaseEyeHeight = P.Default.BaseEyeHeight;
			P.EyeHeight = P.BaseEyeHeight;
		}
	}
	if ( Role == ROLE_Authority )
	{
		if ( RatMut != None )
			RatMut.RemoveMorph(self);
		if ( (Bite != None) && !Bite.bDeleteMe )
			Bite.Destroy();
		if ( (Cam != None) && !Cam.bDeleteMe )
			Cam.Destroy();
	}
	Super.Destroyed();
}

//=============================================================================
// Weapon handling (server)
//=============================================================================

function GiveBite(Pawn P)
{
	local Weapon OldWeapon;

	// ServerFeignDeath() left the real weapon in PendingWeapon while putting it down.
	if ( (SavedWeapon == None) || SavedWeapon.bDeleteMe || (SavedWeapon.Owner != P) )
	{
		if ( (P.PendingWeapon != None) && !P.PendingWeapon.IsA('RatBiteV3') )
			SavedWeapon = P.PendingWeapon;
		else if ( (P.Weapon != None) && !P.Weapon.IsA('RatBiteV3') )
			SavedWeapon = P.Weapon;
	}

	Bite = Spawn(class'RatBiteV3', P);
	if ( Bite == None )
		return;
	Bite.Morph = self;
	Bite.RespawnTime = 0.0;
	Bite.GiveTo(P);
	Bite.bHeldItem = true;
	Bite.bLocked = true;
	Bite.SetBiteParams(RatMut);
	if ( PlayerPawn(P) != None )
		Bite.SetHand(PlayerPawn(P).Handedness);

	OldWeapon = P.Weapon;
	if ( (OldWeapon != None) && (OldWeapon != Bite) )
	{
		OldWeapon.GotoState('Idle2');   // cancel any put-down / bring-up in progress
		OldWeapon.SetDefaultDisplayProperties();
	}
	P.PendingWeapon = None;
	P.Weapon = Bite;
	Bite.BringUp();
}

function RestoreWeapon(Pawn P, bool bDying)
{
	local Weapon W;

	W = SavedWeapon;
	SavedWeapon = None;

	if ( Bite != None )
	{
		Bite.bLocked = false;
		Bite.Destroy(); // removes it from the inventory and clears P.Weapon
		Bite = None;
	}
	if ( (P.Weapon != None) && P.Weapon.IsA('RatBiteV3') )
		P.Weapon = None;
	P.PendingWeapon = None;

	if ( bDying || (P.Health <= 0) )
	{
		// Dying: make the real weapon current so it gets dropped like normal.
		if ( (W != None) && !W.bDeleteMe && (W.Owner == P) )
			P.Weapon = W;
		return;
	}

	if ( (W != None) && !W.bDeleteMe && (W.Owner == P) )
	{
		P.PendingWeapon = W;
		P.ChangedWeapon();
	}
	else
		P.SwitchToBestWeapon();
}

//=============================================================================
// Scaling (server)
//=============================================================================

function SetTargetScale(float NewTarget)
{
	local int Bracket;

	TargetScale = NewTarget;
	if ( (Pawn(Owner) == None) || (Pawn(Owner).PlayerReplicationInfo == None) )
		return;
	Bracket = RatMut.ScoreToBracket(Pawn(Owner).PlayerReplicationInfo.Score);
	if ( Bracket != LastBracket )
	{
		LastBracket = Bracket;
		if ( RatMut.bAnnounceBrackets )
			Pawn(Owner).ReceiveLocalizedMessage(class'RatMessageV3', Bracket);
	}
}

function bool ApplyScale(float S, optional bool bForce)
{
	local Pawn P;
	local float R, H;

	P = Pawn(Owner);
	RatMut.GetCollision(S, R, H);
	if ( !class'RatRush'.static.ResizePawn(P, R, H, bForce) )
		return false;

	RatScale = S;
	P.DrawScale = S;
	// Plant the rat's feet on the bottom of the cylinder.
	P.PrePivot = vect(0,0,1) * (RatMut.MeshFootOffset * S - H);
	P.GroundSpeed = SavedGroundSpeed * RatMut.SpeedFactorFor(S);
    if (bRunningHot)
        P.GroundSpeed *= 1.25;
	P.Visibility = byte(FClamp(SavedVisibility * Sqrt(S), 24, 255));
	UpdateEyeHeight(P);
	return true;
}

simulated function UpdateEyeHeight(Pawn P)
{
	local float Eye;

	// Eye height is measured from the cylinder centre.
	Eye = EyeAboveFeet * P.DrawScale - P.CollisionHeight;
	P.BaseEyeHeight = Eye;
	P.EyeHeight = Eye;
}

simulated function float SqueakPitch()
{
	return FClamp(1.0 / Sqrt(FMax(RatScale, 0.1)), 0.45, 1.8);
}

//=============================================================================
// RatMorphState: the player is a living rat
//=============================================================================

simulated function AttachPanel(Pawn P)
{
    local RatPanel Panel;
    if (bHasPanel || !IsLocalViewer(P) || PlayerPawn(P).myHUD == None)
        return;
    foreach AllActors(class'RatPanel',Panel)
        if (Panel.Owner == P)
        {
            Panel.Subject = self;
            bHasPanel = true;
            return;
        }
    Panel = Spawn(class'RatPanel',P);
    if (Panel != None)
    {
        Panel.Subject = self;
        Panel.RegisterHUDMutator();
        bHasPanel = true;
    }
}

state RatMorphState
{
	simulated function Tick(float DeltaTime)
	{
		local Pawn P;

		P = Pawn(Owner);
		if (PlayerPawn(P) != None && Level.NetMode != NM_DedicatedServer)
			AttachPanel(P);
		if ( Role == ROLE_Authority )
		{
			if ( bEnded )
				return;
			if ( (P == None) || P.bDeleteMe )
			{
				bEnded = true;
				Destroy();
				return;
			}
			if ( P.Health <= 0 )
			{
				if ( !bDead )
					RatDied();
				return;
			}
			ServerTick(PlayerPawn(P), DeltaTime);
		}
		else
			ClientTick(P, DeltaTime);
	}
}

// Dead rat: nothing to drive; keeps the model on the corpse until respawn.
state DeadRat
{
	simulated function Tick(float DeltaTime)
	{
		local Pawn P;

		if ( Role < ROLE_Authority )
			return;
		P = Pawn(Owner);
		if ( (P == None) || P.bDeleteMe )
		{
			bEnded = true;
			Destroy();
		}
		else if ( (P.Health > 0) && !P.IsInState('Dying') )
			EndMorph(true); // respawned without ModifyPlayer (shouldn't happen)
	}
}

// Before Setup has run (clients get this until bDead / state is known).
simulated function Tick(float DeltaTime)
{
	if ( Role < ROLE_Authority )
		ClientTick(Pawn(Owner), DeltaTime);
}

function ServerTick(PlayerPawn P, float DeltaTime)
{
	local float Step, NewScale;

	// Keep the rat model on (some game code resets meshes and skins).
	if ( P.Mesh != RatMesh )
		P.Mesh = RatMesh;

	// Grow / shrink towards the target size.
	if ( (RatScale != TargetScale) && (Level.TimeSeconds >= NextResizeTry) )
	{
		Step = RatMut.GrowRate * DeltaTime;
		if ( TargetScale > RatScale )
			NewScale = FMin(RatScale + Step, TargetScale);
		else
			NewScale = FMax(RatScale - Step, TargetScale);
		if ( !ApplyScale(NewScale) )
			NextResizeTry = Level.TimeSeconds + 0.25; // no room right now, try again shortly
	}

	UpdateEyeHeight(P);
	ForceView(P);
	UpdateFootstepSounds(P);
	UpdateAnimation(P);

	// The bite must stay the current weapon.
	if ( (Bite == None) || Bite.bDeleteMe )
		GiveBite(P);
	else if ( P.Weapon != Bite )
	{
		if ( P.Weapon != None )
			P.Weapon.GotoState('Idle2');
		P.PendingWeapon = None;
		P.Weapon = Bite;
		Bite.BringUp();
	}

	if (Bite != None && !Bite.bDeleteMe && P.Weapon == Bite)
    {
        Bite.HuntTick(P);
        if (bDead || bEnded || P.Health <= 0)
            return;
        if (bRunningHot != Bite.InRage())
        {
            bRunningHot = Bite.InRage();
            P.GroundSpeed = SavedGroundSpeed * RatMut.SpeedFactorFor(RatScale);
            if (bRunningHot)
                P.GroundSpeed *= 1.25;
        }
    }
    CheckBumps(P, DeltaTime);
	BehemothShake(P, DeltaTime);
}

simulated function ClientTick(Pawn P, float DeltaTime)
{
	if ( (P == None) || bDead )
		return;
	if ( !bClientInit )
	{
		bClientInit = true;
		ClientPawn = P;
		SetRatSounds(P);
	}
	UpdateFootstepSounds(P);
	if ( IsLocalViewer(P) )
	{
		UpdateEyeHeight(P);
		UpdateAnimation(P);
	}
}

//=============================================================================
// Animation (server, and the owning client which animates itself)
//=============================================================================

simulated function bool IsMoveAnim(Pawn P, name Seq)
{
	local name G;

	if ( (Seq == 'RatRun') || (Seq == 'RatWalk') )
		return true;
	G = P.GetAnimGroup(Seq);
	if ( (G == 'MovingFire') || (G == 'Ducking') )
		return true;
	return (Seq == 'RunSm') || (Seq == 'RunLg') || (Seq == 'WalkSm') || (Seq == 'WalkLg') || (Seq == 'Walk')
		|| (Seq == 'SwimSm') || (Seq == 'SwimLg');
}

simulated function bool IsIdleAnim(Pawn P, name Seq)
{
	local name G;

	if ( (Seq == 'RatIdle') || (Seq == 'RatSit') || (Seq == 'Fighter') )
		return true;
	G = P.GetAnimGroup(Seq);
	return (G == 'Waiting') || (G == 'Gesture');
}

simulated function UpdateAnimation(Pawn P)
{
	local float Speed, Rate;
	local name Seq;

	if ( (P.Mesh != RatMesh) && (RatMesh != None) )
		return;
	if ( Level.TimeSeconds < BiteAnimEnd )
		return;
	if ( (P.Physics != PHYS_Walking) && (P.Physics != PHYS_Swimming) )
		return; // jumping / falling: the player code plays RatJump / RatLand via its own names

	Seq = P.AnimSequence;
	Speed = VSize(P.Velocity * vect(1,1,0));
	if ( Speed > 10 )
	{
		if ( !IsMoveAnim(P, Seq) || !P.IsAnimating() )
		{
			P.LoopAnim('RatRun', 1.0, 0.1);
			Seq = 'RatRun';
		}
		// Match the leg speed to the ground speed and the rat's size.
		Rate = FClamp(Speed / (180.0 * FMax(P.DrawScale, 0.2)), 0.4, 3.5);
		if ( (P.GetAnimGroup(Seq) == 'Ducking') || (Seq == 'RatWalk') || (Seq == 'WalkSm') || (Seq == 'WalkLg')
			|| (Seq == 'Walk') || (Seq == 'WalkSmFr') || (Seq == 'WalkLgFr') )
			P.AnimRate = Rate * 30.0 / 14.0;
		else
			P.AnimRate = Rate * 30.0 / 20.0;
	}
	else if ( !IsIdleAnim(P, Seq) && ((P.GetAnimGroup(Seq) != 'TakeHit') || !P.IsAnimating()) )
		P.LoopAnim('RatIdle', 1.0, 0.25);
}

// Called by the Rat Bite when it bites.
simulated function PlayBiteAnim(Pawn P, bool bLunge)
{
	if ( P == None )
		return;
	if ( bLunge )
		P.PlayAnim('RatBite', 1.1, 0.05);
	else
		P.PlayAnim('RatBite', 1.6, 0.05);
	BiteAnimEnd = Level.TimeSeconds + 0.3;
}

//=============================================================================
// Sounds and feedback
//=============================================================================

simulated function UpdateFootstepSounds(Pawn P)
{
	local TournamentPlayer TP;
	local Sound S;

	TP = TournamentPlayer(P);
	if ( TP == None )
		return;
	if ( RatScale < 0.6 )
		S = None;               // mice are silent
	else if ( RatScale >= 2.5 )
		S = BehemothStepSound;
	else
		S = RatStepSound;
	if ( TP.Footstep1 != S )
	{
		TP.Footstep1 = S;
		TP.Footstep2 = S;
		TP.Footstep3 = S;
	}
}

simulated function SetRatSounds(Pawn P)
{
	local TournamentPlayer TP;

	P.HitSound1 = SqueakSound;
	P.HitSound2 = SqueakSound;
	P.Land = None;
	if ( PlayerPawn(P) != None )
		PlayerPawn(P).JumpSound = None;
	TP = TournamentPlayer(P);
	if ( TP != None )
	{
		TP.HitSound3 = SqueakSound;
		TP.HitSound4 = SqueakSound;
		TP.LandGrunt = None;
	}
	UpdateFootstepSounds(P);
}

simulated static function RestorePawnSounds(Pawn P)
{
	local TournamentPlayer TP;
	local int i;

	if ( P == None )
		return;
	P.HitSound1 = P.Default.HitSound1;
	P.HitSound2 = P.Default.HitSound2;
	P.Land = P.Default.Land;
	P.Die = P.Default.Die;
	if ( PlayerPawn(P) != None )
		PlayerPawn(P).JumpSound = PlayerPawn(P).Default.JumpSound;
	TP = TournamentPlayer(P);
	if ( TP != None )
	{
		TP.Footstep1 = TP.Default.Footstep1;
		TP.Footstep2 = TP.Default.Footstep2;
		TP.Footstep3 = TP.Default.Footstep3;
		TP.HitSound3 = TP.Default.HitSound3;
		TP.HitSound4 = TP.Default.HitSound4;
		TP.LandGrunt = TP.Default.LandGrunt;
		for ( i=0; i<6; i++ )
			TP.Deaths[i] = TP.Default.Deaths[i];
	}
}

// Squeak when running into walls or into other players.
function CheckBumps(Pawn P, float DeltaTime)
{
	local Pawn Other;
	local vector D;
	local bool bBumped;

	if ( Level.TimeSeconds < NextSqueakTime )
		return;

	if ( (P.Physics == PHYS_Walking) && (VSize(P.Acceleration) > 10)
		&& (VSize(P.Velocity * vect(1,1,0)) < 0.2 * P.GroundSpeed) )
	{
		BlockedTime += DeltaTime;
		if ( BlockedTime > 0.2 )
			bBumped = true;
	}
	else
		BlockedTime = 0;

	if ( !bBumped )
		for ( Other=Level.PawnList; Other!=None; Other=Other.NextPawn )
		{
			if ( (Other != P) && (Other.Health > 0) && Other.bBlockPlayers )
			{
				D = Other.Location - P.Location;
				if ( Abs(D.Z) <= Other.CollisionHeight + P.CollisionHeight + 2 )
				{
					D.Z = 0;
					if ( VSize(D) < Other.CollisionRadius + P.CollisionRadius + 2 )
					{
						bBumped = true;
						break;
					}
				}
			}
		}

	if ( bBumped )
	{
		BlockedTime = 0;
		NextSqueakTime = Level.TimeSeconds + 1.2 + FRand();
		P.PlaySound(SqueakSound, SLOT_Misc, 1.5, false, 400 + 300 * RatScale, SqueakPitch() * (0.9 + 0.2 * FRand()));
	}
}

// A Behemoth's steps shake the screens of nearby players.
function BehemothShake(Pawn P, float DeltaTime)
{
	local Pawn Other;
	local float Dist, Mag;

	if ( (P.Physics != PHYS_Walking) || (RatScale < 2.5) )
	{
		ShakeStepDist = 0;
		return;
	}
	ShakeStepDist += VSize(P.Velocity * vect(1,1,0)) * DeltaTime;
	if ( ShakeStepDist < 70 * RatScale )
		return;
	ShakeStepDist = 0;
	P.MakeNoise(1.0);
	for ( Other=Level.PawnList; Other!=None; Other=Other.NextPawn )
	{
		if ( (PlayerPawn(Other) != None) && (Other.Physics == PHYS_Walking) )
		{
			Dist = VSize(Other.Location - P.Location);
			if ( Dist < 600 * RatScale )
			{
				Mag = 1.0 - Dist / (600 * RatScale);
				PlayerPawn(Other).ShakeView(0.15, 300 * Mag * RatScale, 2 * Mag * RatScale);
			}
		}
	}
}

// True if P is the player whose camera this machine renders.
simulated function bool IsLocalViewer(Pawn P)
{
	local PlayerPawn PP;

	PP = PlayerPawn(P);
	if ( PP == None )
		return false;
	if ( PP.Role == ROLE_AutonomousProxy )
		return true;
	return (Level.NetMode != NM_Client) && (PP.Player != None) && PP.Player.IsA('Viewport');
}

defaultproperties
{
	RatScale=1.000000
	TargetScale=1.000000
	EyeAboveFeet=18.000000
	LastBracket=-1
	SqueakSound=Sound'UnrealShare.Rabbit.CallBn'
	RatStepSound=Sound'UnrealI.Pupae.thumppp'
	BehemothStepSound=Sound'UnrealI.Titan.step1t'
	DrawType=DT_None
	bHidden=False
	bAlwaysRelevant=True
	RemoteRole=ROLE_SimulatedProxy
	NetPriority=2.000000
	bCollideActors=False
	bCollideWorld=False
	bBlockActors=False
	bBlockPlayers=False
	bProjTarget=False
	Physics=PHYS_None
	bGameRelevant=True
}
