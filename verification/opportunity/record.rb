# frozen_string_literal: true

# Runs a sigfactory command in an app and keeps what the last round of the
# rounds handed to the pure decision functions, so that graph.rb can ask
# them again with another input. It observes and changes no decision.
#
#   bundle exec ruby record.rb <new record file> rbs
#
# Run it from the app's root, in its bundle, after `sigfactory init` and
# with `Sigfactory.types_from_bodies = true`. A run that reads its kept
# decisions asks nothing, so remove .sigfactory/results.json first.
#
# Boundary: it leans on the names of Results, Parameters, and
# ScarpProject in the gem of the app's bundle, whatever revision that is,
# and on nothing of verification/. The record is a Marshal file for the
# same gem revision and Ruby, never a format to publish.
require "sigfactory"

module OpportunityRecord
  ROUNDS = [] # one hash a round, by the name of the function asked
  ASKED = {} # the checker's answers since the last round opened

  # A value with a default proc cannot be written, and none is evidence.
  def self.plain(value)
    case value
    when Hash then value.to_h { |key, held| [plain(key), plain(held)] }
    when Array then value.map { plain(_1) }
    else value
    end
  end

  def self.keep(name, args, options, answer)
    kept = options.to_h do |key, value|
      copy = plain(value)
      Marshal.dump(copy)
      [key, copy]
    rescue TypeError => e
      [key, "not recorded: #{e.message}"]
    end
    (ROUNDS.last || ROUNDS.push({}).last)[name] = { args: plain(args), options: kept, answer: }
  end

  module Results
    # The variables are the first question of each round.
    def variables(*args, **options)
      ROUNDS << ASKED.dup
      super.tap { OpportunityRecord.keep(:variables, args, options, _1) }
    end

    def decide(*args, **options) = super.tap { OpportunityRecord.keep(:methods, args, options, _1) }

    def settled?(before, after)
      super.tap do |equal|
        ROUNDS.last[:decisions] = after
        ROUNDS.last[:settled] = equal
      end
    end
  end

  module Parameters
    def decide(*args, **options) = super.tap { OpportunityRecord.keep(:parameters, args, options, _1) }
    def decide_public(*args, **options) = super.tap { OpportunityRecord.keep(:publics, args, options, _1) }
  end

  # What the checker said before a rule of the rounds withheld it: the
  # difference between these and what the decisions were handed is a type
  # that the rounds lost. The checker is asked before the round opens, so
  # its answers wait here for the first question of the round.
  module Checker
    def results(*args, **options) = super.tap { OpportunityRecord::ASKED[:raw_results] = _1 }
    def calls(*args, **options) = super.tap { OpportunityRecord::ASKED[:raw_calls] = _1 }
    def assignments(*args, **options) = super.tap { OpportunityRecord::ASKED[:raw_assignments] = _1 }
  end
end

Sigfactory::Results.singleton_class.prepend OpportunityRecord::Results
Sigfactory::Parameters.singleton_class.prepend OpportunityRecord::Parameters
Sigfactory::ScarpProject.prepend OpportunityRecord::Checker if Sigfactory.const_defined?(:ScarpProject)

target = File.expand_path(ARGV.shift || abort("record.rb <new record file> COMMAND..."))
abort "#{target} exists; name a new file" if File.exist?(target)
code = Sigfactory::CLI.new.run(ARGV)
exit code unless code.zero?
abort "no round ran: the decisions were kept from an earlier run" if OpportunityRecord::ROUNDS.empty?
File.binwrite(target, Marshal.dump(OpportunityRecord::ROUNDS))
