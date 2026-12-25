# frozen_string_literal: true

# The sigfactory command with some of its sources of types taken away, to
# measure what each one is worth. For measuring only: it patches the loaded
# classes of its own process, in a copy of an app that already has its facts,
# and no type it writes is meant to be read by a person.
#
#   LADDER="contracts=rails reader=off" bundle exec ruby ladder_cli.rb rbs
#
#   contracts=all|none|rails|GEM,GEM  the shipped contracts that are there
#   without=GEM,GEM                   the contracts that are not
#   models=off                        no columns, associations, or query methods
#   reader=off                        no types read from the bodies of gems
#   premises=off                      every named premise withdrawn
#   oracle=rails|all|outside          types a person wrote for the methods that have
#                                     none (oracle.rb), to see how far they reach
#
# An app is booted with every contract first. A run that knows fewer asks
# nothing the facts do not answer, so it does not boot again.
require_relative "../../../lib/sigfactory"

module Ladder
  RAILS = %w[actioncable actionmailbox actionmailer actionpack actiontext actionview activejob activemodel activerecord activestorage activesupport railties].freeze
  GIVEN = ENV.fetch("LADDER", "").split.to_h { _1.split("=", 2) }.freeze

  def self.gem_of(contract) = contract.name.partition("/").first

  def self.contracts(all)
    wanted = case GIVEN.fetch("contracts", "all")
             when "all" then nil
             when "none" then []
             when "rails" then RAILS
             else GIVEN["contracts"].split(",")
             end
    without = GIVEN.fetch("without", "").split(",").flat_map { _1 == "rails" ? RAILS : [_1] }
    all.select { (wanted.nil? || wanted.include?(gem_of(_1))) && !without.include?(gem_of(_1)) }
  end

  module Workspace
    def initialize(root, contracts: Sigfactory::Contracts.shipped)
      super(root, contracts: Ladder.contracts(contracts))
      return unless GIVEN["premises"] == "off"

      said = @contracts.flat_map(&:assumed).uniq
      @contracts, = Sigfactory::Contracts.withdraw(@contracts, said) unless said.empty?
      @closed_world = @library_names = @literal_constants = false
      @unread_premises = Sigfactory::Reading::Premises.withdrawn(Sigfactory::Reading::Premises::SENTENCES.values)
    end

    def fresh_facts(...)
      facts = super
      GIVEN["models"] == "off" ? facts.with(models: []) : facts
    end

    private

    def library_types(...) = GIVEN["reader"] == "off" ? [] : super
    def read_from_bodies(...) = GIVEN["reader"] == "off" ? [] : super
  end
end

if (arm = Ladder::GIVEN["oracle"])
  require_relative "oracle"
  Sigfactory::Signatures::Writer.prepend(Module.new do
    define_method(:write) { (@oracle ||= Oracle.new(arm, @facts, known: ->(name) { @declared.declared?(name) })).patch(super()) }
  end)
end
# A run with every contract keeps the facts of the boot. If one of fewer had
# to boot, the facts would no longer be the same for all, so it stops.
if ENV["LADDER_NO_BOOT"]
  Sigfactory::Workspace.prepend(Module.new { def reflect(...) = raise("this run would boot the app again") })
end
# The calls that stats counts, as the checker gave them, for a table of the
# library methods the app calls.
if (path = ENV["LADDER_CALLS"])
  Sigfactory::Stats.singleton_class.prepend(Module.new do
    define_method(:call_coverage) { |files| File.write(path, JSON.generate(files)) && super(files) }
  end)
end
Sigfactory::Workspace.prepend(Ladder::Workspace)
exit Sigfactory::CLI.new.run(ARGV) if $PROGRAM_NAME == __FILE__
