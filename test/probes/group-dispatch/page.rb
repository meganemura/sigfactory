# frozen_string_literal: true

# On a disposable, bootable copy of the shop with Capybara 3.40.0,
# run this file with the case name, then run the spec and sigfactory rbs
# in that copy. Compare the printed class with the return of shown.
# Start with a fresh copy for each case. Only plain returns a session. None should promise one.
cases = {
  "plain" => ["", "let(:title) { 'basket' }"],
  "let" => ["", "let(:page) { 1 }"],
  "record" => ["", "let(:page) { Customer.new }"],
  "subject" => ["", "subject(:page) { 1 }"],
  "method" => ["", "def page = 1"],
  "dynamic" => ["", "define_method(:page) { 1 }"],
  "included" => ["module Pages; def page = 1; end", "include Pages"],
  "configured" => ["module Pages; def page = 1; end\nRSpec.configure { |c| c.include Pages }", ""],
  "shared" => ["RSpec.shared_context('local') { def page = 1 }", "include_context 'local'"],
  "feature" => ["module RSpec::Rails::FeatureExampleGroup; def page = 1; end", ""],
  "current" => ["def Capybara.current_session = 1", ""],
  "singleton" => ["class << Capybara; def current_session = 1; end", ""],
  "define" => ["Capybara.define_singleton_method(:current_session) { 1 }", ""],
  "define_on_class" => ["Capybara.singleton_class.define_method(:current_session) { 1 }", ""],
  "prepend" => ["module Other; def current_session = 1; end\nCapybara.singleton_class.prepend(Other)", ""],
  "pool" => ["def Capybara.session_pool = Hash.new(1)", ""],
  "specified" => ["def Capybara.specified_session = 1", ""],
  "default" => ["Capybara.send(:session_pool).default_proc = proc { 1 }", ""],
  "writer" => ["Capybara.send(:specified_session=, 1)", ""]
}
helper, inner = cases.fetch(ARGV.fetch(0))
abort "use a fresh shop copy" if File.exist?("spec") || !File.read("Gemfile").include?("capybara")
Dir.mkdir("spec")
Dir.mkdir("spec/features")
File.open("config/sigfactory.rb", "a") { _1.puts "\nSigfactory.check_tests = true\nSigfactory.infer_types = true" }
File.open("config/application.rb", "a") { _1.puts "\nrequire 'capybara/dsl'" }
File.write("spec/rails_helper.rb", <<~HELPER)
  require_relative "../config/environment"
  require "rspec/rails"
  require "capybara/rspec"
  #{helper}
HELPER
File.write("spec/features/basket_spec.rb", <<~SPEC)
  require "rails_helper"

  RSpec.describe "basket", type: :feature do
    let(:shown) { page }
    context "inside" do
      #{inner}
      it { puts shown.class.name }
    end
  end
SPEC
