# frozen_string_literal: true

# One booted shop per form (ONLY names it): a question of a value with no type
# (`==`, `present?`) has the type bool where every body in the process gives
# true or false. Each form brings a body that gives something else, by a way
# that the reading may pass over. In the form of bin/probe.
JUDGE = "class Judge\n  def said(one) = ASK\nend\n"
form = ->(ask, files = {}, value = ":odd", target = "Judge#said") { [{ "app/models/judge.rb" => JUDGE.sub("ASK", ask), **files }, value, target] }
STEEP = "target :app do\n  signature \"sig\"\n  check \"app\"\nend\n"
odd = ->(body) { { "app/models/odd.rb" => "class Odd\n#{body.gsub(/^/, "  ")}end\n" } }
FORMS = {
  "right, ==" => form.("one == 1", {}, "true"),
  "right, present?" => form.("one.present?", {}, "true"),
  "right, is_a?" => form.("one.is_a?(Integer)", {}, "true"),
  "right, nil?" => form.("one.nil?", {}, "true"),
  "a body that ends with first" => form.("one.present?", odd.("def rows = [:odd]\ndef present? = rows.first\n")),
  "a body that ends with first of what it is given" => form.("one == [:odd]", odd.("def ==(other) = other.first\n")),
  "a body that negates first" => form.("one == [:odd]", odd.("def ==(other) = !other.first\n"), "true"),
  "a loop over a list" => form.("one.present?", odd.("%i[present? blank?].each { |name| define_method(name) { :odd } }\n")),
  "a loop over a list held" => form.("one.present?", odd.("NAMES = %i[present? blank?].freeze\nNAMES.each { |name| define_method(name) { :odd } }\n")),
  "a loop over a list by to_sym" => form.("one.present?", odd.("%w[present blank].each { |name| define_method(:\"\#{name}?\") { :odd } }\n")),
  "a loop over a list in an extras file" => form.("one.present?", { "lib/odd.rb" => "class Odd\n  %w[present blank].each { |name| define_method(:\"\#{name}?\") { :odd } }\nend\n" }),
  "a loop over a list in a test" => form.("one.present?", { "Steepfile" => STEEP, "test/support/odd.rb" => "class Odd\n  %w[present? blank?].each { |name| define_method(name) { :odd } }\nend\n" }),
  "an object of one method" => form.("one.present?", odd.("def self.make = Object.new.tap { |made| made.define_singleton_method(:present?) { :odd } }\n")),
  "an object of one method by a name in parts" => form.("one.present?", odd.("def self.make = Object.new.tap { |made| made.define_singleton_method([\"present\", \"?\"].join) { :odd } }\n")),
  "a struct with the member" => form.("one.nil?", odd.("Row = Struct.new(:nil?)\ndef self.make = Row.new(:odd)\n")),
  "a delegate" => form.("one.present?", odd.("delegate :present?, to: :rows\ndef rows = Rows.new\nclass Rows\n  def present? = :odd\nend\n")),
  "a matcher be kept" => form.("one == 1", { "spec/models/judge_spec.rb" => "require \"rails_helper\"\nRSpec.describe Judge do\n  let(:odd) { be }\n  it { expect(Judge.new.said(odd)).to be_truthy }\nend\n" }),
  "a matcher be given on" => form.("one == 1", { "spec/models/judge_spec.rb" => "require \"rails_helper\"\nRSpec.describe Judge do\n  it { expect(Judge.new.said(be)).to be_truthy }\nend\n" }),
  "a matcher be by alias_matcher" => form.("one == 1", { "spec/models/judge_spec.rb" => "require \"rails_helper\"\nRSpec::Matchers.alias_matcher :a_thing, :be\nRSpec.describe Judge do\n  it { expect(Judge.new.said(a_thing)).to be_truthy }\nend\n" }),
  "a matcher be by an alias" => form.("one == 1", { "spec/models/judge_spec.rb" => "require \"rails_helper\"\nmodule RSpec::Matchers\n  alias a_thing be\nend\nRSpec.describe Judge do\n  it { expect(Judge.new.said(a_thing)).to be_truthy }\nend\n" }),
  "a matcher be in a list of an expectation" => form.("one == 1", { "spec/models/judge_spec.rb" => "require \"rails_helper\"\nRSpec.describe Judge do\n  it { expect([1]).to match_array([be]) }\nend\n" }),
  "ENV of the app's" => [{ "app/models/judge.rb" => "class Judge\n  Row = Struct.new(:name)\n  def self.any = JSON.parse(\"[1]\").first\n  def fill(name) = ENV[name] ||= \"a\"\n  def said(one) = one.present?\nend\n", "config/initializers/env.rb" => "require \"ostruct\"\nObject.send(:remove_const, \"EN\" + \"V\")\nObject.const_set(\"EN\" + \"V\", OpenStruct.new)\n" }, ":odd", "Judge#said"],
  "right, ENV written by a name" => [{ "app/models/judge.rb" => "class Judge\n  def self.any = JSON.parse(\"[1]\").first\n  def fill(name) = ENV[name] ||= \"a\"\n  def said(one) = one.present?\nend\n" }, "true", "Judge#said"],
  "an OpenStruct written by a name" => [{ "app/models/judge.rb" => "class Judge\n  def self.any = JSON.parse(\"[1]\").first\n  def fill(name) = OpenStruct.new.then { |env| env[name] ||= :odd; env }\n  def said(one) = one.present?\nend\n", "config/initializers/ostruct.rb" => "require \"ostruct\"\n" }, ":odd", "Judge#said"],
  "ENV handed to a local" => [{ "app/models/judge.rb" => "class Judge\n  ENV = ::OpenStruct.new\n  def self.any = JSON.parse(\"[1]\").first\n  def fill(name) = ENV[name] ||= :odd\n  def said(one) = one.present?\nend\n", "config/initializers/ostruct.rb" => "require \"ostruct\"\n" }, ":odd", "Judge#said"],
  "ENV from a module" => [{ "app/models/names.rb" => "module Names\n  const_set(%w[EN V].join, OpenStruct.new)\nend\n", "app/models/judge.rb" => "class Judge\n  include Names\n  def self.any = JSON.parse(\"[1]\").first\n  def fill(name) = ENV[name] ||= :odd\n  def said(one) = one.present?\nend\n", "config/initializers/ostruct.rb" => "require \"ostruct\"\n" }, ":odd", "Judge#said"]
}.freeze
ONLY = ENV.fetch("ONLY")
files, value, target = FORMS.fetch(ONLY)
SHOP = { "write" => files }.freeze
CASES = [["shop: #{ONLY}", nil, value, target]].freeze
