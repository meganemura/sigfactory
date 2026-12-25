# frozen_string_literal: true

# The sigfactory command, which also writes the calls that `stats` counts, as
# the checker gave them, to the file in PLACES_CALLS. For measuring only.
require_relative "../../../lib/sigfactory"

require_relative "accessor_trial"

if (path = ENV["PLACES_CALLS"])
  Sigfactory::Stats.singleton_class.prepend(Module.new do
    define_method(:call_coverage) { |files| File.write(path, JSON.generate(files)) && super(files) }
  end)
end
exit Sigfactory::CLI.new.run(ARGV) if $PROGRAM_NAME == __FILE__
