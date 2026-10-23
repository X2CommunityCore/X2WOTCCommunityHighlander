class X2Effect_Solace extends X2Effect_Persistent;

var private array<name> DamageTypeImmunities;

function bool IsEffectCurrentlyRelevant(XComGameState_Effect EffectGameState, XComGameState_Unit TargetUnit)
{
	local XComGameState_Unit SourceUnit;

	SourceUnit = XComGameState_Unit(`XCOMHISTORY.GetGameStateForObjectID(EffectGameState.ApplyEffectParameters.SourceStateObjectRef.ObjectID));
	
	if (SourceUnit == none || SourceUnit.IsDead() || TargetUnit == none || TargetUnit.IsDead())
		return false;

	if (SourceUnit.ObjectID != TargetUnit.ObjectID)
	{
		// Begin Issue #1631 - Exclude units which are not friendly to the source
		if (!SourceUnit.IsFriendlyUnit(TargetUnit))
			return false;
		// End Issue #1631
		//  jbouscher: uses tile range rather than unit range so the visual check can match this logic
		if (!class'Helpers'.static.IsTileInRange(SourceUnit.TileLocation, TargetUnit.TileLocation, class'X2Ability_PsiOperativeAbilitySet'.default.SOLACE_DISTANCE_SQ))
			return false;
	}

	return true;
}

function bool ProvidesDamageImmunity(XComGameState_Effect EffectState, name DamageType)
{
	local XComGameState_Unit TargetUnit;

	if (DamageTypeImmunities.Find(DamageType) != INDEX_NONE)
	{
		TargetUnit = XComGameState_Unit(`XCOMHISTORY.GetGameStateForObjectID(EffectState.ApplyEffectParameters.TargetStateObjectRef.ObjectID));
		return IsEffectCurrentlyRelevant(EffectState, TargetUnit);
	}
	return false;
}

// Begin Issue #1631 - Helper function to get a specific psi-operative's solace instance 
// rather than whatever GetUnitAffectedByEffectState returns first
static function XComGameState_Effect GetSolaceEffectFromSource(XComGameState_Unit TargetUnit, int SourceObjectID)
{
	local XComGameState_Effect EffectState;
	local int i;

	for (i = 0; i < TargetUnit.AffectedByEffectNames.Length; ++i)
	{
		if (TargetUnit.AffectedByEffectNames[i] != default.EffectName)
			continue;

		EffectState = XComGameState_Effect(`XCOMHISTORY.GetGameStateForObjectID(TargetUnit.AffectedByEffects[i].ObjectID));
		if (EffectState != none && EffectState.ApplyEffectParameters.SourceStateObjectRef.ObjectID == SourceObjectID)
			return EffectState;
	}

	return none;
}
// End Issue #1631

function OnUnitChangedTile(const out TTile NewTileLocation, XComGameState_Effect EffectState, XComGameState_Unit TargetUnit)
{
	local XComGameStateHistory History;
	local XComGameState_Unit SourceUnit;
	local XComGameState_Effect OtherEffect;
	local bool bAddTarget;
	local int i;
	// Variable for Issue #1631
	local bool bSourceAlive;

	History = `XCOMHISTORY;
	if (TargetUnit.ObjectID != EffectState.ApplyEffectParameters.SourceStateObjectRef.ObjectID)
	{
		SourceUnit = XComGameState_Unit(History.GetGameStateForObjectID(EffectState.ApplyEffectParameters.SourceStateObjectRef.ObjectID));
		// Begin Issue #1631 - Keep the psi operative in the perk target list whilst alive. If m_ActiveTargetCount drops to zero,
		// XComPerkContentInst will end its duration and destroy itself, effectively killing the aura target PFX.
		if (SourceUnit != none)
		{
			bSourceAlive = SourceUnit.IsAlive();			
			OtherEffect = GetSolaceEffectFromSource(SourceUnit, SourceUnit.ObjectID);
			if (OtherEffect != none)
			{
				OtherEffect.UpdatePerkTarget(bSourceAlive);
			}
			bAddTarget = bSourceAlive && TargetUnit.IsAlive() && SourceUnit.IsFriendlyUnit(TargetUnit)
			&& class'Helpers'.static.IsTileInRange(SourceUnit.TileLocation, NewTileLocation, class'X2Ability_PsiOperativeAbilitySet'.default.SOLACE_DISTANCE_SQ);
			EffectState.UpdatePerkTarget(bAddTarget);
		}
		// End Issue #1631
	}
	else
	{
		//  When the source moves, check all other targets and update them
		SourceUnit = TargetUnit;
		// Begin Issue #1631 - Keep the psi operative in the perk target list while alive, see above
		bSourceAlive = SourceUnit.IsAlive();
		if (EffectState.ApplyEffectParameters.TargetStateObjectRef.ObjectID == EffectState.ApplyEffectParameters.SourceStateObjectRef.ObjectID)
			EffectState.UpdatePerkTarget(bSourceAlive);
		// End Issue #1631
		for (i = 0; i < EffectState.ApplyEffectParameters.AbilityInputContext.MultiTargets.Length; ++i)
		{
			if (EffectState.ApplyEffectParameters.AbilityInputContext.MultiTargets[i].ObjectID != SourceUnit.ObjectID)
			{
				TargetUnit = XComGameState_Unit(History.GetGameStateForObjectID(EffectState.ApplyEffectParameters.AbilityInputContext.MultiTargets[i].ObjectID));
				OtherEffect = GetSolaceEffectFromSource(TargetUnit, SourceUnit.ObjectID);
				if (OtherEffect != none)
				{
					// Begin Issue #1631 - Only play the PFX on units still friendly to a living source
					bAddTarget = bSourceAlive && SourceUnit.IsFriendlyUnit(TargetUnit) 
					&& class'Helpers'.static.IsTileInRange(NewTileLocation, TargetUnit.TileLocation, class'X2Ability_PsiOperativeAbilitySet'.default.SOLACE_DISTANCE_SQ);
					OtherEffect.UpdatePerkTarget(bAddTarget);
					// End Issue #1631
				}
			}
		}
	}
}

DefaultProperties
{
	EffectName="Solace"
	DuplicateResponse=eDupe_Ignore
	DamageTypeImmunities(0)="Mental"
	DamageTypeImmunities(1)="Disorient"
	DamageTypeImmunities(2)="stun"
	DamageTypeImmunities(3)="Unconscious"
}
