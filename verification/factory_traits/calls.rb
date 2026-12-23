# frozen_string_literal: true

# The type that the checker gives each call with traits, in a booted copy of
# the fixture shop. FORM is calls, hook, hook2, hooke, or global.
# Usage: bundle exec ruby calls.rb CHECKOUT FORM

$stdout.sync = true
$:.unshift "#{ARGV[0]}/lib", "#{ARGV[0]}/test"
require "minitest"; require "tmpdir"; Dir.chdir ARGV[0]
require "#{ARGV[0]}/test/test_helper"
Minitest.singleton_class.send(:define_method, :run) { |*| true } rescue nil
BASE = +"FactoryBot.define do\n%s\nfactory :customer do\nname { \"Aki\" }\nemail { \"a@example.com\" }\ntrait(:draft) { skip_create }\ntrait(:quiet) { email { \"q@example.com\" } }\ntrait(:told) { after(:create) { |c| c.reload } }\n%s\nend\n%s\nend\n"
CALLS = <<~'RUBY'.lines.map(&:strip)
create(:customer, :quiet)
create(:customer, *%i[quiet])
create(:customer, *%i[quiet draft])
create(:customer, *["quiet", "draft"])
create(:customer, *LIST)
create(:customer, *names)
create(:customer, :quiet, *names)
create(:customer, :quiet, name)
create(:customer, :quiet, name.to_sym)
create(:customer, :quiet, (name ? :draft : :quiet))
create(:customer, :quiet, (:draft if name))
create(:customer, :quiet, **names)
create(:customer, :quiet, names)
create(:customer, :quiet, { name: "A" })
create(:customer, :quiet, "dra" + "ft")
create(:customer, :quiet, "dra#{name}")
create(:customer, :quiet, :"dra#{name}")
create(:customer, :quiet, one)
create(:customer, :quiet, held)
create(:customer, :quiet, @held)
create(:customer, :quiet, HELD)
create(:customer, :quiet, "quiet".sub("quiet", "draft"))
create(:customer, :quiet, [:draft].first)
create(:customer, :quiet, TWO.fetch(:a))
create_list(:customer, 1, :quiet, name)
create_list(:customer, 1, :quiet, :draft)
create_pair(:customer, :quiet, name)
create(name, :quiet)
create(:customer, :quiet).tap { |c| c.destroy }
%w[quiet draft].map { |t| create(:customer, t) }.first
%i[quiet draft].map { |t| create(:customer, t) }.first
FactoryBot.create(:customer, :quiet, name)
public_send(:create, :customer, :draft)
RUBY
Dir.mktmpdir do |dir|
  Shop.copy(dir, database: true)
  BASE.sub!("trait(:draft) { skip_create }", "") if ARGV[1].match?(/hookn|global/)
  global, own, after, extra = case ARGV[1]
    when "calls" then ["", "", "", ""]
    when "hook" then ["", "trait(:hook) { after(:build) { |c| def c.save!(*) = self } }", "", ""]
    when "hookn", "hooke" then ["", "trait(:hook) { after(:build) { |c| def c.save!(*) = self } }", "", ""]
    when "hook2" then ["", "trait(:hook) { after(:build) { |c| c.define_singleton_method(:save!) { self } } }", "", ""]
    when "hook3" then ["", "trait(:hook) { after(:build) { |c| c.extend(Odd) } }", "", "module Odd\n  def save!(*) = self\nend\n"]
    when "hook4" then ["", "trait(:hook) { after(:build) { |c| c.stubs(:save!) } }", "", ""]
    when "invalid" then ["", "trait(:hook) { before(:create) { throw :abort } }", "", ""]
    when "global" then ["trait(:hook) { bb }", "trait(:bb) { name { \"b\" } }", "factory(:two, class: \"Customer\") { name { \"B\" }; trait(:bb) { skip_create } }", ""]
  end
  Probe.write(dir, "test/factories/customers.rb", BASE % [global, own, after])
  Probe.write(dir, "app/models/odd.rb", extra) unless extra.empty?
  Probe.write(dir, "config/initializers/factories.rb", "Rails.application.config.after_initialize { FactoryBot.find_definitions }\n")
  calls = ARGV[1] == "calls" ? CALLS : ["create(:customer, :quiet)", "create(:customer, :hook)", "create(:customer, :quiet, :hook)"]
  defs = calls.each_with_index.map { |c, i| "  def m#{i}(name, names) = #{c}.nme\n" }.join
  Probe.write(dir, "app/services/made_customers.rb", "class MadeCustomers\n  include FactoryBot::Syntax::Methods\n  LIST = %i[quiet draft].freeze\n  HELD = :draft\n  TWO = { a: :draft }\n  def one = :draft\n  def held = @held ||= \"draft\"\n#{defs}end\n")
  p Shop.sigfactory(dir, "facts").first, Shop.sigfactory(dir, "rbs").first
  _, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/made_customers.rb")
  types = out.scan(/made_customers\.rb:(\d+):\d+: \[error\] (.*)/).group_by { _1[0].to_i }
  calls.each_with_index { |c, i| puts "#{c.ljust(62)} #{(types[8 + i] || [[0, "-"]]).map { |x| x[1][0, 110] }.join(" / ")}" }
end
exit!(0)
