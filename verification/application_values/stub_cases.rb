# frozen_string_literal: true

# A test that puts a stub in place of a method, and a body that calls it.
# One booted shop a form (`ONLY` picks one, `NAMES=1` lists them).
# [name, the reader's body, the test's line, value]
T = "require 'test_helper'\nclass PretendTest < ActiveSupport::TestCase\n  test('a') { %s }\nend\n"
FORMS = [
  ["own method, minitest stub", "def held = own\n  def own = 'a'", T % "CrateReader.new.stub(:own, 3) { }", "3"],
  ["own method, mocha", "def held = own\n  def own = 'a'", T % "CrateReader.any_instance.stubs(:own).returns(3)", "3"],
  ["own method, rspec", "def held = own\n  def own = 'a'", T % "allow_any_instance_of(CrateReader).to receive(:own).and_return(3)", "3"],
  ["Time.zone, stub", "def held = Time.zone.name", T % "Time.stub(:zone, 3) { }", "3"],
  ["Rails.application, stub", "def held = Rails.application", T % "Rails.stub(:application, 3) { }", "3"],
  ["Time.current, stub", "def held = Time.current", T % "Time.stub(:current, 3) { }", "3"],
]
if ENV["NAMES"]; puts FORMS.map(&:first); exit; end
FORM = FORMS.find { _1[0] == ENV["ONLY"] } || FORMS[0]
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => { "app/models/crate_reader.rb" => "class CrateReader\n  #{FORM[1]}\nend\n", "test/models/pretend_test.rb" => FORM[2] } }
CASES = [[FORM[0], nil, FORM[3], "CrateReader#held"]]
