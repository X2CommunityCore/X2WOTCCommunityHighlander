//------------------------------------------------------------------------------------------------
// Used by the visualizer system to control a Visualization Actor
//------------------------------------------------------------------------------------------------
class X2Action_PlaySoundAndFlyOver extends X2Action;

//Configuration Variables
//************************************************************************************************
var SoundCue							TheSoundCue;
var string								FlyOverMessage;
var string								FlyOverIcon;
var EWidgetColor						MessageColor; 
var name                                CharSpeech;
var float								LookAtDuration;
var float                               DelayDuration;
var bool								BlockUntilFinished;
var X2Camera_LookAtActorTimed			LookAtActorCamera;
var ETeam                               FlyoverVisibilityTeam;
var int									MessageBehavior;
//************************************************************************************************

var vector								ActorLocation;
var StateObjectReference				ActorObjectID;

event bool BlocksAbilityActivation()
{
	return false;
}

event HandleNewUnitSelection()
{
	if( LookAtActorCamera != None )
	{
		`CAMERASTACK.RemoveCamera(LookAtActorCamera);
		LookAtActorCamera = None;
	}
}

function bool ShouldPlayFlyover()
{
	local XComGameState_Unit UnitState;

	// unit owned by local player
	if( Unit.IsMine() )
	{
		return true;
	}

	// enemy unit concealed
	UnitState = XComGameState_Unit(Metadata.StateObject_NewState);
	if( UnitState != None && UnitState.IsConcealed() )
	{
		return false;
	}
	
	return (!class'Engine'.static.GetEngine().IsMultiPlayerGame() || //Not MP - show the sound and flyover
		!UnitPawn.bHidden);					//MP, but the unit is visible
}

//------------------------------------------------------------------------------------------------
simulated state Executing
{
Begin:

	if( ShouldPlayFlyover() )
	{
		if(TheSoundCue != None)
		{
			PlaySound(TheSoundCue, true);
		}

		if(FlyOverMessage != "")
		{
			ActorLocation = (Unit != none) ? Unit.GetLocation() : Metadata.VisualizeActor.Location;

			// Start Issue #324 - refactor the code to prevent 'accessed none' log warnings.
			if (X2VisualizerInterface(Metadata.VisualizeActor) != none)
			{
				if (Metadata.StateObject_NewState != none)
				{
					ActorObjectID = Metadata.StateObject_NewState.GetReference();
				}
				else
				{
					ActorObjectID.ObjectID = 0;
				}
			}
			// End Issue #324

			if(FlyoverVisibilityTeam == eTeam_None)
			{
				`PRES.QueueWorldMessage(FlyOverMessage, ActorLocation, ActorObjectID, MessageColor, MessageBehavior, , Unit.m_eTeamVisibilityFlags, , , , , FlyOverIcon, , , , , , , , true );
			}
			else
			{
				`PRES.QueueWorldMessage(FlyOverMessage, ActorLocation, ActorObjectID, MessageColor, MessageBehavior, , FlyoverVisibilityTeam, , , , , FlyOverIcon, , , , , , , , true);
			}
		}

		if(CharSpeech != '')
		{
			Unit.UnitSpeak(CharSpeech);
		}

		if( !bNewUnitSelected && LookAtDuration > 0 && !ShouldSkipCameraLookat() )
		{
			LookAtActorCamera = new class'X2Camera_LookAtActorTimed';
			LookAtActorCamera.ActorToFollow = Unit;
			LookAtActorCamera.LookAtDuration = LookAtDuration;
			LookAtActorCamera.UseTether = false;
			LookAtActorCamera.Priority = eCameraPriority_LookAt;
			LookAtActorCamera.UpdateWhenInactive = true;
			`CAMERASTACK.AddCamera(LookAtActorCamera);
			`Pres.m_kUIMouseCursor.HideMouseCursor();

			if( BlockUntilFinished )
			{
				while( LookAtActorCamera != None && !LookAtActorCamera.HasTimerExpired )
				{
					Sleep(0.0);
				}
			}
		}

		if( !bNewUnitSelected && BlockUntilFinished )
		{
			Sleep(DelayDuration * GetDelayModifier());
		}
	}

	CompleteAction();
}

function bool ShouldSkipCameraLookat()
{
	local XComGameState_Unit VisualizedGameState;
	local XComGameStateContext_Ability ChainStartContext;

	if( !ShouldAddCameras() )
	{
		return true;
	}

	/// HL-Docs: ref:Bugfixes; issue:1256
	/// Prevents the infamous 'Running-Melee-Bug' where units circumstantially run off the edge of the map during
	/// a moving melee attack. This is a two-part fix: 1: Skip "camera look-at" steps in the visualizer
	/// if a unit is interrupting its own running melee (The attack then has to wait for the look-at to finish,
	/// which may never occur once the unit is running off into the distance). 2: Don't restore full speed to
	/// pawns which interrupt their own moves with abilities with no fire action (X2Action_AbilityPerkStart).
	// Start Issue #1256
	if (IsInterruptingOwnRunningMelee())
	{
		return true;
	}
	// End Issue #1256

	// if this flyover is being played on a unit that is in a framed ability, then skip the camera.
	// they are already guaranteed to be framed on screen, and the camera constantly jumping around
	// mid ability looks really bad. This is a systemic feature, please do not hack around it
	// unless design is okay with it!
	VisualizedGameState = Unit.GetVisualizedGameState();
	ChainStartContext = XComGameStateContext_Ability(VisualizedGameState.GetParentGameState().GetContext().GetFirstStateInEventChain().GetContext());

	if(ChainStartContext != none)
	{
		return ChainStartContext.ShouldFrameAbility();
	}

	return false;
}

// Start Issue #1256 - Check if this unit's own running melee is currently interrupted
function bool IsInterruptingOwnRunningMelee()
{
	local XComGameStateContext_Ability InterruptedAbility;
	local X2AbilityTemplate Template;
	local int Top;

	Top = VisualizationMgr.InterruptionStack.Length - 1;
	if (Unit == none || Top < 0)
		return false;

	InterruptedAbility = XComGameStateContext_Ability(VisualizationMgr.InterruptionStack[Top].InterruptContext);
	if (InterruptedAbility == none
		|| InterruptedAbility.InputContext.MovementPaths.Length == 0
		|| InterruptedAbility.InputContext.SourceObject.ObjectID != Unit.ObjectID)
		return false;

	Template = class'X2AbilityTemplateManager'.static.GetAbilityTemplateManager().FindAbilityTemplate(InterruptedAbility.InputContext.AbilityTemplateName);
	return Template != none && Template.bSkipMoveStop;
}
// End Issue #1256

//------------------------------------------------------------------------------------------------
simulated function SetSoundAndFlyOverParameters(SoundCue _Cue, string _FlyOverMessage, Name nSpeech, EWidgetColor _MessageColor, optional string _FlyOverIcon = "", optional float _LookAtDuration = 0.0f, optional bool _BlockUntilFinished = false, optional ETeam _VisibleTeam = eTeam_None, optional int _MessageBehavior = 0 /*class'UIWorldMessageMgr'.const.FXS_MSG_BEHAVIOR_FLOAT*/)
{
	TheSoundCue = _Cue;
	FlyOverMessage = _FlyOverMessage;
	MessageColor = _MessageColor;
	CharSpeech = nSpeech;
	FlyOverIcon = _FlyOverIcon;
	LookAtDuration = _LookAtDuration;
	BlockUntilFinished = _BlockUntilFinished;
	FlyoverVisibilityTeam = _VisibleTeam;
	MessageBehavior = _MessageBehavior;
}

defaultproperties
{
	LookAtDuration = 0.0f
	DelayDuration = 0.0f
	FlyoverVisibilityTeam = eTeam_None
}