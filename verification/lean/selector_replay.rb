# frozen_string_literal: true

require "tmpdir"
require "fileutils"

module SelectorReplay
  def self.verify(lines)
    Dir.mktmpdir do |dir|
      %w[ReceiverTransfer LookupPair PartialSuper GuardedSuper SuperPrefixFrame SuperReach ReloadDispatch RestoreEntry RelationFirst ScopeDispatch RevisionGuard RollbackObject CreateCompletion ResultRelay ResultContext Outbox EnqueueFailure ArgumentBinding KeywordHash KeywordFields KeywordTransfer SiblingEntry SiblingFormal KeywordAliasAst KeywordResult RecordClosure DecisionReuse DecisionPaths DecisionInventory DecisionSlots DecisionRevision DecisionDispatch DecisionSuper DecisionConditional SuperLeft SuperArray SuperOrWrite SuperEffects SuperRescue SuperEnsure EnsureSend EnsureContext BareRaise RaiseGuard RaiseBoundary EachWrapper NonemptyProducer ArrayDispatch ArrayReach DelegateEquality DelegateError DirectCause RaiseFactory RescueOrder RescueEffects RescueSiblings RescueLookup RescueReplay TailFrame RecordMerge RecordWidth RecordHistory RecordBranches RecordCorrelation RecordDemand RecordRead RecordEdge RecordSchema RecordSyntax ParametersMerge PermitTransfer PermitSuffix PermitDiff PermitOrder PermitPairs PermitPolicy KeywordRead KeywordEffects KeywordFootprint KeywordCaptures KeywordSites KeywordReceiver KeywordArguments KeywordLiterals RelayArity Withdrawal RelayWithdrawal Positionals RestReceiver NewBinding PublicForward RespondBranch ReflectionEdit DelegateWindow ConditionalEdits HandlerMembership OccurrenceAgreement OccurrenceResult ExecutedSuper CallerDecision PredicateTree SaveBoundary SavePredicate PredicateReuse PredicateOperand BooleanQuery PredicateRecheck PredicateReads PredicateLookup PredicateSuper PredicateChain FallbackDiff FallbackEffects SuperWrite FrozenSuper WriteOrder ArgumentPrefix SafeArgument SafeChain ComparisonUse ComparisonEffect AttributeRead PrefixInventory SuperInventory SuperResult SharedHandlers HandlerPath GuardedHandler HandlerSource SelectorRoutes PrimitiveSend SendLookup SelectorBound RenderReflection SelectorBinding MissingBinding MissingRecheck ForwardingSite GeneratedDelegation DelegationTemplate DelegationCache DelegationObservation DelegationBootstrap DispatchEffects MixinFootprint ConstructorRegion ConstructorRecheck YieldSource ArrayWrites CallerInventory EachSelector MixinAlias ConstantSnapshot MixinPath MixinSamples MixinCapture MixinTickets MixinAst MixinBranch].each { |n| FileUtils.cp(File.join(__dir__, "#{n}.lean"), dir) }
      %w[Lookup PartialLookup Super Forward Defaults Dependent Constructor Rebind KeywordPacket].each { |n| FileUtils.cp(File.join(__dir__, "../experiments/method_ast/#{n}.lean"), dir) }
      FileUtils.cp(File.expand_path("../contracts/gems/actionpack/controller_renders/ControllerRenders.lean", __dir__), dir)
      FileUtils.cp(File.expand_path("../contracts/gems/actionpack/strong_parameters/StrongParameters.lean", __dir__), dir)
      file = File.join(dir, "Compare.lean")
      File.write(file, lines.join("\n"))
      runner = File.expand_path("../../bin/lean-run", __dir__)
      raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", file)
    end
  end
end
