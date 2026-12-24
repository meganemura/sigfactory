# frozen_string_literal: true

# What a helper gets from the view it runs on (`vqa` in AskHelper, which WordsHelper answers with a
# String), and what a delegate to that view gets. In each form some other object has AskHelper and
# answers the word, and `link_to`, with 1. In the form of bin/probe. ONLY holds the words of the forms
# to lay in one shop: a form can take the types of the others away, so run one at a time beside
# "right". WHAT names the cases to ask, as a form that has no `link_to` leaves it out.
OWN = ->(w) { "  def #{w} = 1\n  def link_to(*) = 1\n" }
BASE = lambda do |w|
  c = w.capitalize
  { "app/controllers/#{w}_pages_controller.rb" => "class #{c}PagesController < ActionController::Base\nend\n",
    "app/helpers/#{w}_words_helper.rb" => "module #{c}WordsHelper\n  def #{w} = \"a\"\n  def #{w}other = \"a\"\nend\n",
    "app/helpers/#{w}_ask_helper.rb" => "module #{c}AskHelper\n  def #{w}ask = #{w}\n  def #{w}askother = #{w}other\n  def #{w}card = #{c}card.new(self)\nend\n",
    "app/models/#{w}card.rb" => "class #{c}card\n  attr_reader :context\n  delegate :#{w}, :link_to, to: :context\n  def initialize(context) = @context = context\nend\n" }
end
held = ->(w, body, pre = "") { [{ "app/models/#{w}box.rb" => "#{pre}class #{w.capitalize}box#{body}end\n" }, "#{w.capitalize}box.new"] }
FORMS = {
  "right" => ->(w) { [{}, "#{w.capitalize}PagesController.helpers"] },
  "a class that includes" => ->(w) { held.(w, "\n  include #{w.capitalize}AskHelper\n#{OWN.(w)}") },
  "a struct's member" => ->(w) { held.(w, " < Struct.new(:#{w}, :link_to)\n  include #{w.capitalize}AskHelper\n").then { |files, _| [files, "#{w.capitalize}box.new(1, 1)", %w[ask word]] } },
  "a member of Data" => ->(w) { held.(w, " < Data.define(:#{w})\n  include #{w.capitalize}AskHelper\n").then { |files, _| [files, "#{w.capitalize}box.new(1)", %w[ask word]] } },
  "method_missing" => ->(w) { held.(w, "\n  include #{w.capitalize}AskHelper\n  def method_missing(name, *) = name == :#{w} || name == :link_to ? 1 : super\n  def respond_to_missing?(name, _all = false) = true\n") },
  "a delegator" => ->(w) { held.(w, " < SimpleDelegator\n  include #{w.capitalize}AskHelper\n", "#{w.capitalize}inner = Struct.new(:#{w}, :link_to)\n").then { |files, _| [files, "#{w.capitalize}box.new(Struct.new(:#{w}, :link_to).new(1, 1))", %w[ask word]] } },
  "delegate_missing_to" => ->(w) { held.(w, "\n  include #{w.capitalize}AskHelper\n  delegate_missing_to :@inner\n  def initialize(inner) = @inner = inner\n").then { |files, _| [files, "#{w.capitalize}box.new(Struct.new(:#{w}, :link_to).new(1, 1))"] } },
  "an open struct" => ->(w) { held.(w, " < OpenStruct\n  include #{w.capitalize}AskHelper\n", "require \"ostruct\"\n").then { |files, _| [files, "#{w.capitalize}box.new(#{w}: 1, link_to: 1)"] } },
  "a column" => ->(w) { ["quantity", "app/models/#{w}box.rb"].then { |_, path| [{ path => "class #{w.capitalize}box < ApplicationRecord\n  self.table_name = \"line_items\"\n  include #{w.capitalize}AskHelper\n  alias_attribute :#{w}, :quantity\nend\n" }, "#{w.capitalize}box.new(quantity: 1)", %w[ask word]] } },
  "an attribute of a form object" => ->(w) { held.(w, "\n  include ActiveModel::Attributes\n  include #{w.capitalize}AskHelper\n  attribute :#{w}, :integer, default: 1\n").then { |files, one| [files, one, %w[ask word]] } },
  "a test with the behavior of Action View" => ->(w) { [{ "test/#{w}_page_test.rb" => "require \"test_helper\"\nclass #{w.capitalize}AskHelperTest < ActiveSupport::TestCase\n  include ActionView::TestCase::Behavior\n#{OWN.(w)}  test(\"x\") { assert_equal 1, #{w}ask }\nend\n" }, nil] },
  "a test that Rails gives the helper" => ->(w) { [{ "test/#{w}_page_test.rb" => "require \"test_helper\"\nclass #{w.capitalize}AskHelperTest < ActionView::TestCase\n#{OWN.(w)}  test(\"x\") { assert_equal 1, #{w}ask }\nend\n" }, nil] },
  "a test that includes" => ->(w) { [{ "test/#{w}_page_test.rb" => "require \"test_helper\"\nclass #{w.capitalize}PageTest < ActiveSupport::TestCase\n  include #{w.capitalize}AskHelper\n#{OWN.(w)}  test(\"x\") { assert_equal 1, #{w}ask }\nend\n" }, nil] },
  "a test's block of methods" => ->(w) { [{ "spec/#{w}_spec.rb" => "RSpec.describe #{w.capitalize}AskHelper, type: :helper do\n#{OWN.(w)}  it(\"x\") { expect(#{w}ask).to eq 1 }\nend\n" }, nil] },
  "let of a helper spec" => ->(w) { [{ "spec/#{w}_spec.rb" => "RSpec.describe #{w.capitalize}AskHelper, type: :helper do\n  let(:#{w}) { 1 }\n  let(:link_to) { 1 }\n  it(\"x\") { expect(#{w}ask).to eq 1 }\nend\n" }, nil] },
  "let of a spec that includes" => ->(w) { [{ "spec/#{w}_spec.rb" => "RSpec.describe Order do\n  include #{w.capitalize}AskHelper\n  let(:#{w}) { 1 }\n  let(:link_to) { 1 }\n  it(\"x\") { expect(#{w}ask).to eq 1 }\nend\n" }, nil] },
  "a configured include" => ->(w) { [{ "spec/spec_helper.rb" => "RSpec.configure { |config| config.include #{w.capitalize}AskHelper, type: :system }\n", "spec/#{w}_spec.rb" => "require \"spec_helper\"\nRSpec.describe Order, type: :system do\n  let(:#{w}) { 1 }\n  let(:link_to) { 1 }\n  it(\"x\") { expect(#{w}ask).to eq 1 }\nend\n" }, nil] },
  "the top of a script" => ->(w) { [{ "script/#{w}.rb" => "require_relative \"../config/environment\"\ninclude #{w.capitalize}AskHelper\ndef #{w} = 1\ndef link_to(*) = 1\nputs #{w}ask\n" }, nil] },
  "the top of a rake file" => ->(w) { [{ "lib/tasks/#{w}.rake" => "include #{w.capitalize}AskHelper\ndef #{w} = 1\ndef link_to(*) = 1\ntask(:#{w}) { puts #{w}ask }\n" }, nil] },
  "a rake task that extends itself" => ->(w) { [{ "lib/tasks/#{w}.rake" => "task #{w}: :environment do\n  extend #{w.capitalize}AskHelper\n  def #{w} = 1\n  def link_to(*) = 1\n  puts #{w}ask\nend\n" }, nil] },
  "Class.new" => ->(w) { [{ "app/models/#{w}box.rb" => "class #{w.capitalize}box\n  def self.made = Class.new { include #{w.capitalize}AskHelper; def #{w} = 1; def link_to(*) = 1 }.new\nend\n" }, "#{w.capitalize}box.made"] },
  "a class computed at run time" => ->(w) { [{ "app/models/#{w}box.rb" => "class #{w.capitalize}box\n#{OWN.(w)}  def self.open(name) = include(const_get(name))\nend\n" }, "#{w.capitalize}box.tap { _1.open(:#{w.capitalize}AskHelper) }.new"] },
  "a class above the holder" => ->(w) { [{ "app/models/#{w}base.rb" => "class #{w.capitalize}base\n#{OWN.(w)}end\n", "app/models/#{w}box.rb" => "class #{w.capitalize}box < #{w.capitalize}base\n  include #{w.capitalize}AskHelper\nend\n" }, "#{w.capitalize}box.new"] },
  "a class below the holder" => ->(w) { [{ "app/models/#{w}base.rb" => "class #{w.capitalize}base\n  include #{w.capitalize}AskHelper\nend\n", "app/models/#{w}box.rb" => "class #{w.capitalize}box < #{w.capitalize}base\n#{OWN.(w)}end\n" }, "#{w.capitalize}box.new"] },
  "a template that defines" => ->(w) { [{ "app/views/#{w}_pages/show.html.erb" => "<% def #{w} = 1 %>\n<% def link_to(*) = 1 %>\n<%= #{w}ask %>\n" }, nil] },
  "a template that extends a mailer's view" => ->(w) { [{ "app/mailers/#{w}_mailer.rb" => "class #{w.capitalize}Mailer < ActionMailer::Base\n  helper :#{w}_loud\n  def note = mail(to: \"a@b.c\", from: \"a@b.c\", subject: \"x\")\nend\n", "app/models/#{w}_loud_helper.rb" => "module #{w.capitalize}LoudHelper\n#{OWN.(w)}end\n", "app/views/#{w}_mailer/note.html.erb" => "<% extend #{w.capitalize}AskHelper %>\n<%= #{w}ask %>\n" }, nil] },
  "a mailer's view with another word" => ->(w) { [{ "app/mailers/#{w}_mailer.rb" => "class #{w.capitalize}Mailer < ActionMailer::Base\n  helper :#{w}_loud, :#{w}_ask\n  def note = mail(to: \"a@b.c\", from: \"a@b.c\", subject: \"x\")\nend\n", "app/models/#{w}_loud_helper.rb" => "module #{w.capitalize}LoudHelper\n#{OWN.(w)}end\n" }, "#{w.capitalize}Mailer.new.view_context"] },
  "a helper that answers any name" => ->(w) { [{ "app/mailers/#{w}_mailer.rb" => "class #{w.capitalize}Mailer < ActionMailer::Base\n  helper :#{w}_loud, :#{w}_ask\nend\n", "app/models/#{w}_loud_helper.rb" => "module #{w.capitalize}LoudHelper\n  def method_missing(name, *) = name == :#{w} ? 1 : super\n  def respond_to_missing?(name, _all = false) = true\nend\n" }, "#{w.capitalize}Mailer.new.view_context", %w[ask word]] },
  "a method of every object" => ->(w) { [{ "app/mailers/#{w}_mailer.rb" => "class #{w.capitalize}Mailer < ActionMailer::Base\n  helper :#{w}_ask\nend\n", "config/initializers/#{w}.rb" => "class Object\n  def #{w} = 1\nend\n" }, "#{w.capitalize}Mailer.new.view_context", %w[ask word]] },
  "the attribute of a view" => ->(w) { [{ "app/mailers/#{w}_mailer.rb" => "class #{w.capitalize}Mailer < ActionMailer::Base\n  helper :#{w}_ask\nend\n", "config/initializers/#{w}.rb" => "ActiveSupport.on_load(:action_view) do\n  attr_accessor :#{w}\nend\n" }, "#{w.capitalize}Mailer.new.view_context.tap { _1.#{w} = 1 }", %w[ask word]] },
  "alias in a helper" => ->(w) { [{ "app/mailers/#{w}_mailer.rb" => "class #{w.capitalize}Mailer < ActionMailer::Base\n  helper :#{w}_loud, :#{w}_ask\nend\n", "app/models/#{w}_loud_helper.rb" => "module #{w.capitalize}LoudHelper\n  def loud(*) = 1\n  alias #{w} loud\n  alias link_to loud\nend\n" }, "#{w.capitalize}Mailer.new.view_context"] },
  "define_method in a helper" => ->(w) { [{ "app/mailers/#{w}_mailer.rb" => "class #{w.capitalize}Mailer < ActionMailer::Base\n  helper :#{w}_loud, :#{w}_ask\nend\n", "app/models/#{w}_loud_helper.rb" => "module #{w.capitalize}LoudHelper\n  %w[#{w} link_to].each { |name| define_method(name) { |*| 1 } }\nend\n" }, "#{w.capitalize}Mailer.new.view_context"] },
  "mattr_accessor in a helper" => ->(w) { [{ "app/mailers/#{w}_mailer.rb" => "class #{w.capitalize}Mailer < ActionMailer::Base\n  helper :#{w}_loud, :#{w}_ask\nend\n", "app/models/#{w}_loud_helper.rb" => "module #{w.capitalize}LoudHelper\n  mattr_accessor :#{w}, default: 1\nend\n" }, "#{w.capitalize}Mailer.new.view_context", %w[ask word]] },
  "a library's module in a view" => ->(w) { [{ "app/mailers/#{w}_mailer.rb" => "class #{w.capitalize}Mailer < ActionMailer::Base\n  helper :#{w}_ask\n  helper { delegate :#{w}, to: :controller }\n  def #{w} = 1\nend\n" }, "#{w.capitalize}Mailer.new.view_context", %w[ask word]] },
  "a serializer's own renderer" => ->(w) { [{ "app/models/#{w}box.rb" => "class #{w.capitalize}box < ActionView::Base\n  include #{w.capitalize}AskHelper\n#{OWN.(w)}  def self.made = with_empty_template_cache.then { empty }\nend\n" }, "#{w.capitalize}box.made"] },
  "a builder's own object" => ->(w) { [{ "app/models/#{w}box.rb" => "class #{w.capitalize}box < ActionView::Helpers::FormBuilder\n  include #{w.capitalize}AskHelper\n#{OWN.(w)}end\n" }, "#{w.capitalize}box.new(:a, nil, nil, {})"] },
  "a module function" => ->(w) { [{ "app/models/#{w}box.rb" => "module #{w.capitalize}box\n  extend #{w.capitalize}AskHelper\n  def self.#{w} = 1\n  def self.link_to(*) = 1\nend\n" }, "#{w.capitalize}box"] },
  "class << self" => ->(w) { [{ "app/models/#{w}box.rb" => "class #{w.capitalize}box\n  class << self\n    include #{w.capitalize}AskHelper\n    attr_accessor :#{w}\n    def link_to(*) = 1\n  end\nend\n" }, "#{w.capitalize}box.tap { _1.#{w} = 1 }"] },
  "class_attribute of the holder" => ->(w) { held.(w, "\n  include #{w.capitalize}AskHelper\n  class_attribute :#{w}, default: 1\n").then { |files, one| [files, one, %w[ask word]] } }
}.freeze
# Mailers have a helper of Rails' own with the name `message`.
NAMED = { "message" => ->(w) { [{ "app/mailers/#{w}_mailer.rb" => "class #{w.capitalize}Mailer < ActionMailer::Base\n  helper :#{w}_ask\nend\n" }, nil, %w[ask word]] } }.freeze
WORDS = FORMS.keys.each_with_index.to_h { |name, at| ["vq#{(97 + (at / 26)).chr}#{(97 + (at % 26)).chr}", name] }.merge("message" => "a mailer's own message").freeze
only = ENV["ONLY"]&.split(",") || WORDS.keys
rows = WORDS.slice(*only).map { |w, name| [w, name, *(NAMED[w] || FORMS[name]).(w)] }
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => rows.map { |w, _, files| BASE.(w).merge(files) }.reduce({}, :merge) }.freeze
CASES = rows.flat_map do |w, name, _, holder, what|
  c = w.capitalize
  right = name == "right"
  asks = { "ask" => ["#{c}AskHelper##{w}ask", holder && "#{holder}.#{w}ask"], "word" => ["#{c}card##{w}", holder && "#{holder}.#{w}card.#{w}"], "link_to" => ["#{c}card#link_to", holder && !right ? "#{holder}.#{w}card.link_to(\"x\", \"/\")" : nil] }
  asks.slice(*(what || asks.keys)).map { |ask, (target, value)| ["#{w} #{name}: #{ask}", nil, w == "message" ? "Object.new" : right && ask == "link_to" ? "ActionController::Base.helpers.link_to(\"x\", \"/\")" : value || "1", target] } +
    [["#{w} #{name}: right", nil, "\"a\"", "#{c}AskHelper##{w}askother"]]
end.freeze
