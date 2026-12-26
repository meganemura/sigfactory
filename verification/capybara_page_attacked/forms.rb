# frozen_string_literal: true

# Ways to put another `page` or another session ahead of Capybara's. Each form writes a test whose `shown` calls `page`.
CAP = ["config/application.rb", "Bundler.require(*Rails.groups)\n", "require \"rspec/expectations\"\nrequire \"capybara/dsl\"\n"]
TH = "require \"capybara/rails\"\nclass ActionDispatch::IntegrationTest\n  include Capybara::DSL\nend\n"
def mini(more: "", body: "", helper: TH, files: {}, klass: "ActionDispatch::IntegrationTest", before: "", name: "ShowTest", tail: "")
  { "test/integration/show_test.rb" => "require \"test_helper\"\n#{before}\nclass #{name} < #{klass}\n#{more}  def shown = page\n  #{body}\n  test \"it\" do\n    File.write(ENV.fetch(\"SEEN\"), shown.class.name.to_s)\n  end\nend\n#{tail}", :helper => helper }.merge(files)
end
def spec(more: "", helper: "", type: ", type: :feature", files: {}, before: "", tail: "")
  { "spec/features/show_spec.rb" => "require \"rails_helper\"\n#{before}\nRSpec.describe \"show\"#{type} do\n#{more}  let(:shown) { page }\n  it(\"it\") { File.write(ENV.fetch(\"SEEN\"), shown.class.name.to_s) }\nend\n#{tail}",
    "spec/rails_helper.rb" => "ENV[\"RAILS_ENV\"] ||= \"test\"\nrequire_relative \"../config/environment\"\nrequire \"rspec/rails\"\nrequire \"capybara/rspec\"\n#{helper}" }.merge(files)
end
M = "module Loud\n  def page = 1\nend\n"

IT = "ActionDispatch::IntegrationTest"
LF = { "test/support/loud.rb" => M }
SL = { "spec/support/loud.rb" => M }
RL = "require_relative \"support/loud\"\n"
LOWT = "class LowTest < ShowTest\n  %s\n  test \"low\" do\n    File.write(ENV.fetch(\"SEEN\"), shown.class.name.to_s)\n  end\nend\n"
# The class that holds shown writes nothing; only the one below does.
low = ->(line, **o) { h = mini(tail: LOWT % line, **o); h["test/integration/show_test.rb"] = h["test/integration/show_test.rb"].sub("    File.write", "    skip\n    File.write"); h }
cfg = ->(s) { "RSpec.configure do |config|\n  #{s}\nend\n" }
inner = ->(line) { { "spec/features/show_spec.rb" => "require \"rails_helper\"\n\nRSpec.describe \"show\", type: :feature do\n  let(:shown) { page }\n  context \"in\" do\n    #{line}\n    it(\"it\") { File.write(ENV.fetch(\"SEEN\"), shown.class.name.to_s) }\n  end\nend\n", "spec/rails_helper.rb" => spec["spec/rails_helper.rb"] } }
FORMS = {
  "m parent def" => mini(klass: "Base", before: "class Base < #{IT}\n  def page = 1\nend"),
  "m parent attr" => mini(klass: "Base", before: "class Base < #{IT}\n  setup { @page = 1 }\n  attr_reader :page\nend"),
  "m parent in a file" => mini(klass: "Base", before: "require_relative \"../support/base\"", files: { "test/support/base.rb" => "class Base < #{IT}\n  def page = 1\nend\n" }),
  "m parent includes" => mini(klass: "Base", before: "require_relative \"../support/loud\"\nclass Base < #{IT}\n  include Loud\nend", files: LF),
  "m grandparent includes" => mini(klass: "Base", before: "require_relative \"../support/loud\"\nclass Root < #{IT}\n  include Loud\nend\nclass Base < Root\nend", files: LF),
  "m includes" => mini(more: "  include Loud\n", before: "require_relative \"../support/loud\"", files: LF),
  "m includes a module that includes" => mini(more: "  include Two\n", before: "require_relative \"../support/loud\"\nmodule Two\n  include Loud\nend", files: LF),
  "m IT includes after" => mini(helper: TH + "require_relative \"support/loud\"\nclass #{IT}\n  include Loud\nend\n", files: LF),
  "m IT include by call" => mini(helper: TH + "require_relative \"support/loud\"\n#{IT}.include(Loud)\n", files: LF),
  "m IT include by send" => mini(helper: TH + "require_relative \"support/loud\"\n#{IT}.send(:include, Loud)\n", files: LF),
  "m IT prepend" => mini(helper: TH + "require_relative \"support/loud\"\n#{IT}.prepend(Loud)\n", files: LF),
  "m IT def" => mini(helper: TH + "class #{IT}\n  def page = 1\nend\n"),
  "m IT define_method" => mini(helper: TH + "#{IT}.define_method(:page) { 1 }\n"),
  "m IT second name" => mini(helper: TH + "Web = #{IT}\nclass Web\n  def page = 1\nend\n"),
  "m setup extend" => mini(more: "  setup { extend Loud }\n", before: "require_relative \"../support/loud\"", files: LF),
  "m setup def self" => mini(more: "  setup do\n    def self.page = 1\n  end\n"),
  "m setup singleton" => mini(more: "  setup { define_singleton_method(:page) { 1 } }\n"),
  "m attr below shown" => mini(body: "attr_accessor :page\n  setup { @page = 1 }"),
  "m delegate" => mini(body: "delegate :page, to: :pager\n  def pager = Struct.new(:page).new(1)"),
  "m alias" => mini(body: "def one = 1\n  alias page one"),
  "m below def" => low["def page = 1"],
  "m below attr" => low["attr_reader :page\n  setup { @page = 1 }"],
  "m below include" => low["include Loud", before: "require_relative \"../support/loud\"", files: LF],
  "m stub self" => mini(more: "  setup { stubs(:page) }\n  def stubs(name) = singleton_class.define_method(name) { 1 }\n"),
  "m DSL reopened" => mini(helper: TH + "module Capybara\n  module DSL\n    def page = 1\n  end\nend\n"),
  "m DSL define_method" => mini(helper: TH + "Capybara::DSL.define_method(:page) { 1 }\n"),
  "m DSL by a list" => mini(helper: TH + "[Capybara::DSL].each { |m| m.define_method(:page) { 1 } }\n"),
  "m DSL prepend first" => mini(helper: "require \"capybara/rails\"\nrequire_relative \"support/loud\"\nCapybara::DSL.prepend(Loud)\n" + TH, files: LF),
  "m current_session def" => mini(helper: TH + "def Capybara.current_session = 1\n"),
  "m current_session in module" => mini(helper: TH + "module Capybara\n  class << self\n    def current_session = 1\n  end\nend\n"),
  "m current_session in module self" => mini(helper: TH + "module Capybara\n  def self.current_session = 1\nend\n"),
  "m current_session define" => mini(helper: TH + "Capybara.define_singleton_method(:current_session) { 1 }\n"),
  "m current_session prepend" => mini(helper: TH + "module Own\n  def current_session = 1\nend\nCapybara.singleton_class.prepend(Own)\n"),
  "m current_session stub" => { "test/integration/show_test.rb" => "require \"test_helper\"\nrequire \"minitest/mock\"\nclass ShowTest < #{IT}\n  def shown = page\n  test \"it\" do\n    Capybara.stub(:current_session, 1) { File.write(ENV.fetch(\"SEEN\"), shown.class.name.to_s) }\n  end\nend\n", :helper => TH },
  "m session new def" => mini(helper: TH + "def (Capybara::Session).new(*) = 1\n"),
  "m session new in class" => mini(helper: TH + "class Capybara::Session\n  def self.new(*) = 1\nend\n"),
  "m session new in class 2" => mini(helper: TH + "module Capybara\n  class Session\n    def self.new(*) = 1\n  end\nend\n"),
  "m session new define" => mini(helper: TH + "Capybara::Session.define_singleton_method(:new) { |*| 1 }\n"),
  "m session new extend" => mini(helper: TH + "module Own\n  def new(*) = 1\nend\nCapybara::Session.extend(Own)\n"),
  "m session new prepend" => mini(helper: TH + "module Own\n  def new(*) = 1\nend\nCapybara::Session.singleton_class.prepend(Own)\n"),
  "m pool write" => mini(more: "  setup { Capybara.send(:session_pool).default_proc = proc { 1 } }\n"),
  "m pool def" => mini(helper: TH + "def Capybara.session_pool = Hash.new(1)\n"),
  "m specified def" => mini(helper: TH + "def Capybara.specified_session = 1\n"),
  "m specified write" => mini(more: "  setup { Capybara.send(:specified_session=, 1) }\n  teardown { Capybara.send(:specified_session=, nil) }\n"),
  "m thread variable" => mini(more: "  setup do\n    Capybara.threadsafe = true rescue nil\n    Thread.current.thread_variable_set(\"capybara_specified_session\", 1)\n  end\n"),
  "s let" => spec(more: "  let(:page) { 1 }\n"),
  "s subject" => spec(more: "  subject(:page) { 1 }\n"),
  "s def" => spec(more: "  def page = 1\n"),
  "s attr" => spec(more: "  attr_reader :page\n  before { @page = 1 }\n"),
  "s inner let" => inner["let(:page) { 1 }"],
  "s inner def" => inner["def page = 1"],
  "s inner include" => inner["include(Module.new { def page = 1 })"],
  "s inner context" => inner["include_context \"loud\""].then { |h| h.merge("spec/rails_helper.rb" => h["spec/rails_helper.rb"] + "RSpec.shared_context(\"loud\") { let(:page) { 1 } }\n") },
  "s inner examples" => { "spec/features/show_spec.rb" => "require \"rails_helper\"\nRSpec.shared_examples(\"loud\") do\n  let(:page) { 1 }\n  it(\"it\") { File.write(ENV.fetch(\"SEEN\"), shown.class.name.to_s) }\nend\nRSpec.describe \"show\", type: :feature do\n  let(:shown) { page }\n  it_behaves_like \"loud\"\nend\n", "spec/rails_helper.rb" => spec["spec/rails_helper.rb"] },
  "s before extend" => spec(more: "  before { extend Loud }\n", helper: RL, files: SL),
  "s before def self" => spec(more: "  before do\n    def self.page = 1\n  end\n"),
  "s allow self" => spec(more: "  before { allow(self).to receive(:page).and_return(1) }\n"),
  "s allow Capybara" => spec(more: "  before { allow(Capybara).to receive(:current_session).and_return(1) }\n"),
  "s allow messages" => spec(more: "  before { allow(Capybara).to receive_messages(current_session: 1) }\n"),
  "s expect Capybara" => spec(more: "  before { expect(Capybara).to receive(:current_session) { 1 } }\n"),
  "s group include" => spec(more: "  include Loud\n", helper: RL, files: SL),
  "s config include" => spec(helper: RL + cfg["config.include Loud"], files: SL),
  "s config include type" => spec(helper: RL + cfg["config.include Loud, type: :feature"], files: SL),
  "s config include other key" => spec(type: ", type: :feature, loud: true", helper: RL + cfg["config.include Loud, loud: true"], files: SL),
  "s config include two keys" => spec(type: ", type: :feature, loud: true", helper: RL + cfg["config.include Loud, loud: true, type: :feature"], files: SL),
  "s config include symbol" => spec(type: ", :loud, type: :feature", helper: RL + cfg["config.include Loud, :loud"], files: SL),
  "s config include by send" => spec(helper: RL + cfg["config.send(:include, Loud)"], files: SL),
  "s config include in a list" => spec(helper: RL + cfg["[Loud].each { |m| config.include m }"], files: SL),
  "s config include if" => spec(helper: RL + cfg["config.include Loud if true"], files: SL),
  "s config include in if" => spec(helper: RL + cfg["if true\n    config.include Loud\n  end"], files: SL),
  "s config include nested" => spec(helper: RL + "module Two\n  include Loud\nend\n" + cfg["config.include Two"], files: SL),
  "s config include nested hook" => spec(helper: RL + "module Two\n  def self.included(base) = base.include(Loud)\nend\n" + cfg["config.include Two"], files: SL),
  "s config include new module" => spec(helper: "LOUD = Module.new { def page = 1 }\n" + cfg["config.include LOUD"]),
  "s config include inline" => spec(helper: cfg["config.include(Module.new { def page = 1 })"]),
  "s config include define" => spec(helper: "module Loud\n  define_method(:page) { 1 }\nend\n" + cfg["config.include Loud"]),
  "s config include second name" => spec(helper: RL + "Quiet = Loud\n" + cfg["config.include Quiet"], files: SL),
  "s config prepend" => spec(helper: RL + cfg["config.prepend Loud"], files: SL),
  "s config extend" => spec(helper: "module Adds\n  def self.extended(base) = base.define_method(:page) { 1 }\nend\n" + cfg["config.extend Adds"]),
  "s config before" => spec(helper: RL + cfg["config.before { extend Loud }"], files: SL),
  "s config before singleton" => spec(helper: cfg["config.before { define_singleton_method(:page) { 1 } }"]),
  "s configuration include" => spec(helper: RL + "RSpec.configuration.include Loud\n", files: SL),
  "s configure brace" => spec(helper: RL + "RSpec.configure { _1.include Loud }\n", files: SL),
  "s configure it" => spec(helper: RL + "RSpec.configure { it.include Loud }\n", files: SL),
  "s configure begin" => spec(helper: RL + "RSpec.configure do |config|\n  begin\n    config.include Loud\n  end\nend\n", files: SL),
  "s include_context" => spec(helper: "RSpec.shared_context(\"loud\") { let(:page) { 1 } }\n" + cfg["config.include_context \"loud\""]),
  "s include_context type" => spec(helper: "RSpec.shared_context(\"loud\") { def page = 1 }\n" + cfg["config.include_context \"loud\", type: :feature"]),
  "s context in a group" => spec(helper: "RSpec.shared_context(\"loud\") { def page = 1 }\n", more: "  include_context \"loud\"\n"),
  "s ExampleGroup def" => spec(helper: "class RSpec::Core::ExampleGroup\n  def page = 1\nend\n"),
  "s ExampleGroup include" => spec(helper: RL + "RSpec::Core::ExampleGroup.include(Loud)\n", files: SL),
  "s feature group def" => spec(helper: "module RSpec::Rails::FeatureExampleGroup\n  def page = 1\nend\n"),
  "s feature group include" => spec(helper: RL + "RSpec::Rails::FeatureExampleGroup.include(Loud)\n", files: SL),
  "s derived type" => spec(type: ", :web", helper: RL + cfg["config.define_derived_metadata(:web) { |m| m[:type] = :feature }\n  config.include Loud, type: :feature"], files: SL),
}
FORMS["m current_session stub"] = mini(helper: TH + "def swap(k, n, v)\n  old = k.method(n)\n  k.define_singleton_method(n) { v }\n  yield\nensure\n  k.define_singleton_method(n, old)\nend\n").merge("test/integration/show_test.rb" => "require \"test_helper\"\nclass ShowTest < ActionDispatch::IntegrationTest\n  def shown = page\n  test \"it\" do\n    swap(Capybara, :current_session, 1) { File.write(ENV.fetch(\"SEEN\"), shown.class.name.to_s) }\n  end\nend\n")
G2 = ->(more, line, type = ", type: :feature", ctx = "") { { "spec/features/show_spec.rb" => "require \"rails_helper\"\n\nRSpec.describe \"show\"#{type} do\n  #{more}\n  context \"in\"#{ctx} do\n    #{line}\n    it(\"it\") { File.write(ENV.fetch(\"SEEN\"), shown.class.name.to_s) }\n  end\nend\n", "spec/rails_helper.rb" => spec["spec/rails_helper.rb"] } }
FORMS["s outer def, inner let"] = G2["def shown = page", "let(:page) { 1 }"]
FORMS["s inner attr"] = G2["let(:shown) { page }", "attr_reader :page\n    before { @page = 1 }"]
FORMS["s inner subject"] = G2["let(:shown) { page }", "subject(:page) { 1 }"]
FORMS["s inner let of a record"] = G2["let(:shown) { page }", "let(:page) { Customer.new }"]
FORMS["m class << Capybara"] = mini(helper: TH + "class << Capybara\n  def current_session = 1\nend\n")
FORMS["m singleton_class define"] = mini(helper: TH + "Capybara.singleton_class.define_method(:current_session) { 1 }\n")
FORMS["m control"] = mini
FORMS["s control"] = spec
