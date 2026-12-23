# frozen_string_literal: true

# Which statements in the block of a load hook the reading takes as run at
# boot. Run it with -Ilib in a checkout. An expected answer stands beside each.

require "sigfactory"
require "sigfactory/view_writes"

HOOKS = { "base" => ["ActionController::Base"], "mailer" => ["ActionMailer::Base"], "both" => ["ActionMailer::Base", "ActionController::Base"] }.freeze
ON = "ActiveSupport.on_load(%s) { %s }"
CALL = "helper Loud"
# A text, whether the boot loaded its file, and whether the call has run.
TEXTS = [
  [format(ON, ":base", CALL), true, true],
  [format(ON, ":other", CALL), true, false],
  [format(ON, "NAME", CALL), true, false],
  [format(ON, ":base, run_once: true", CALL), true, false],
  ["#{format(ON, ":base", CALL)} if X", true, false],
  ["class A; def go = #{format(ON, ":base", CALL)}; end", true, false],
  ["initializer(\"a\") { #{format(ON, ":base", CALL)} }", true, false],
  [format(ON, ":base", "def self.go = helper(Loud)"), true, false],
  [format(ON, ":base", "tap { helper Loud }"), true, false],
  [format(ON, ":base", "CardsController.helper Loud"), true, false],
  ["Mine.on_load(:base) { helper Loud }", true, false],
  [format(ON, ":base", CALL), false, false],
  [format(ON, ":both", CALL), false, false],
  [format(ON, ":mailer", CALL), false, true],
  [format(ON, ":mailer", "CardsController.helper Loud"), false, false],
  [format(ON, ":mailer", "class CardsController; helper Loud; end"), false, false]
].freeze
wrong = TEXTS.reject do |text, loaded, run|
  Sigfactory::ViewWrites.place({ "a.rb" => text }, ran: loaded ? Set["a.rb"] : Set[], hosted: Set[], hooks: HOOKS).nil? == run
end
puts "#{TEXTS.size} texts, #{wrong.size} wrong"
wrong.each { |text, loaded, _| puts "MISS #{"loaded" if loaded} #{text}" }
