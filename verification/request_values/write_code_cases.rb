# frozen_string_literal: true

# GEM=<unpacked rails_param with a gemspec> ruby write_code_cases.rb DIR writes
# code_forms.rb as cases of bin/probe, with the request that shows the value.
require_relative "code_forms"
S = File.expand_path("../../test/fixture/shop", __dir__)
G = File.expand_path(ENV.fetch("GEM"))
CODE.each do |n, (more, run, target)|
  w = BASE.merge(more)
  if n == "v_gem"
    lock = "PATH\n  remote: #{G}\n  specs:\n    rails_param (1.3.1)\n\n" + File.read("#{S}/Gemfile.lock")
    lock = lock.sub(/^DEPENDENCIES\n(?:  [a-q].*\n)*/) { _1 + "  rails_param!\n" }.sub(/^CHECKSUMS\n(?:  [a-q].*\n)*/) { _1 + "  rails_param (1.3.1)\n" }
    w = w.merge("Gemfile" => File.read("#{S}/Gemfile") + "gem \"rails_param\", path: \"#{G}\"\n", "Gemfile.lock" => lock)
  end
  run = %q{(require "action_controller/test_case"; require "active_support/testing/autorun" if false; ActiveSupport::Dependencies; f = File.read("test/controllers/crates_controller_test.rb").sub(/^require.*\n/, ""); eval(f); t = CratesControllerTest.new(CratesControllerTest.runnable_methods.first); r = t.run; r.failures.map(&:message).join[0,200])} if run == :test
  body = "(ActionController::Base.allow_forgery_protection = false; s = ActionDispatch::Integration::Session.new(Rails.application); s.host! \"localhost\"; z = (#{run}); Kept.seen || [s.response&.status, z.to_s[0,200], s.response&.body.to_s[/exception_message[^<]*<[^<]*|<h1>.*/].to_s[0,150]].inspect)"
  File.write("#{ARGV.fetch(0)}/#{n}_shop_cases.rb", "RUN = #{body.inspect}.freeze\nSHOP = #{{ "write" => w, "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]] }.inspect}.freeze\nCASES = [[#{n.inspect}, nil, \":odd\", #{(target || "Kept#initialize(item)").inspect}]].freeze\n")
end
