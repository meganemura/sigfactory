# frozen_string_literal: true

require "tmpdir"
require "fileutils"

module SelectorReplay
  # Ruby 4.1 can wrap one instruction sequence in distinct Ruby objects.
  # Ask the VM whether the fixture enters this exact body. Identical source
  # compiled a second time must miss. These relay fixtures never recurse.
  def self.enters?(iseq, method, *args)
    hit = false
    TracePoint.new(:call, :b_call) { hit = true }.enable(target: iseq, target_thread: Thread.current) do
      method.call(*args)
    end
    hit
  end

  def self.verify(lines)
    Dir.mktmpdir do |dir|
      %w[Positionals NewBinding PublicForward RespondBranch ReflectionEdit DelegateWindow ConditionalEdits HandlerMembership OccurrenceAgreement OccurrenceResult ExecutedSuper CallerDecision PredicateTree SaveBoundary SavePredicate ReceiptClaim ReceiptFlow PredicateReuse PredicateOperand BooleanQuery PredicateRecheck PredicateReads PredicateLookup PredicateSuper PredicateChain FallbackDiff FallbackEffects SuperWrite FrozenSuper WriteOrder ArgumentPrefix SafeArgument SafeChain ComparisonUse ComparisonEffect AttributeRead PrefixInventory SuperInventory SuperResult SharedHandlers HandlerPath GuardedHandler HandlerSource SelectorRoutes PrimitiveSend SendLookup SelectorBound SelectorBinding MissingBinding MissingRecheck ForwardingSite GeneratedDelegation DelegationTemplate DelegationCache DelegationObservation DelegationBootstrap DispatchEffects MixinFootprint MixinAlias MixinAst MixinBranch].each { |n| FileUtils.cp(File.join(__dir__, "#{n}.lean"), dir) }
      %w[Lookup PartialLookup Super].each { |n| FileUtils.cp(File.join(__dir__, "../experiments/method_ast/#{n}.lean"), dir) }
      FileUtils.cp(File.expand_path("../contracts/gems/actionpack/controller_renders/ControllerRenders.lean", __dir__), dir)
      file = File.join(dir, "Compare.lean")
      File.write(file, lines.join("\n"))
      runner = File.expand_path("../../bin/lean-run", __dir__)
      raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", file)
    end
  end
end
