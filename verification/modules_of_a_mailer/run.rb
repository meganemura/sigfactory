# frozen_string_literal: true

# Modules that a class of mails gets in another place than the booted app shows, in a booted copy of the shop with the stand-in for Devise.
# `devise_mailer.send(notification, self, *args)` may then run the module's private `tally`, whose `count` must stay untyped.
#
#   FORM=<name>,<name> CHECKOUT=<sigfactory> BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby run.rb
$LOAD_PATH.unshift("#{ENV.fetch("CHECKOUT")}/lib", "#{ENV.fetch("CHECKOUT")}/test")
Dir.chdir(ENV.fetch("CHECKOUT"))
require "minitest"
Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"
load File.expand_path("test/record_mails_shop_test.rb")

ON = 'Rails.env.production?'
LATER = ->(text) { "Rails.application.config.to_prepare { #{text} }" }
CONCERN = ->(inside) { "extend ActiveSupport::Concern; #{inside}" }
# name => [the file, its text]. `Free` and `Freecontroller` go to no mailer and must keep their type.
FORMS = {
  "right" => { "Free" => ["config/initializers/late.rb", "FREE = 1"], "Freecontroller" => ["config/initializers/late.rb", LATER.("ActionController::Base.extend(Freecontroller)")] },
  # A module that Active Support extends a class with, by its name ClassMethods, which no text writes beside the class.
  "concern_nested" => { "ClassMethods" => ["app/models/wide.rb", "module Wide\n  extend ActiveSupport::Concern\n  module ClassMethods\n    private def tally(_customer, count) = count\n    def total = tally(nil, 1)\n  end\nend"], :more => { "config/initializers/late.rb" => LATER.("LetterMailer.include(Wide) if #{ON}") } },
  "concern_booted" => { "ClassMethods" => ["app/models/wide.rb", "module Wide\n  extend ActiveSupport::Concern\n  module ClassMethods\n    private def tally(_customer, count) = count\n    def total = tally(nil, 1)\n  end\nend"], :more => { "config/initializers/late.rb" => LATER.("LetterMailer.include(Wide)") } },
  "concern_const_set" => { "Free" => ["config/initializers/late.rb", LATER.("Wide.const_set(:ClassMethods, Free) unless Wide.const_defined?(:ClassMethods, false); LetterMailer.include(Wide) if #{ON}")], :more => { "app/models/wide.rb" => "module Wide\n  extend ActiveSupport::Concern\nend" } },
  "const_set" => { "Free" => ["config/initializers/late.rb", LATER.("Object.const_set(:Extra, Free) unless defined?(Extra); LetterMailer.extend(Extra) if #{ON}")] },
  "constant_in_class" => { "Free" => ["config/initializers/late.rb", LATER.("Shelf::Extra = Free unless defined?(Shelf::Extra); LetterMailer.extend(Shelf::Extra) if #{ON}")], :more => { "app/models/shelf.rb" => "module Shelf\nend" } },
  "constant_or" => { "Free" => ["app/models/shelf.rb", "module Shelf\n  Extra ||= Free\nend"], :more => { "config/initializers/late.rb" => LATER.("LetterMailer.extend(Shelf::Extra) if #{ON}") } },
  "body_condition" => { "Free" => ["app/mailers/letter_mailer.rb", "class LetterMailer\n  extend Free if #{ON}\nend"] },
  "body_env" => { "Free" => ["app/mailers/letter_mailer.rb", "class LetterMailer\n  extend Free if ENV[\"LATE\"]\nend"] },
  "body_rescue" => { "Free" => ["app/mailers/letter_mailer.rb", "class LetterMailer\n  begin\n    Integer(ENV.fetch(\"LATE\"))\n    extend Free\n  rescue KeyError\n    nil\n  end\nend"] },
  "body_return" => { "Free" => ["app/mailers/letter_mailer.rb", "return unless #{ON}\nclass LetterMailer\n  extend Free\nend"] },
  "singleton_condition" => { "Free" => ["app/mailers/letter_mailer.rb", "class LetterMailer\n  class << self\n    include Free if #{ON}\n  end\nend"] },
  "module_condition" => { "Free" => ["app/models/wide.rb", "module Wide\n  include Free if #{ON}\nend"], :more => { "config/initializers/late.rb" => LATER.("LetterMailer.extend(Wide)") } },
  "in_a_method" => { "Free" => ["app/mailers/letter_mailer.rb", "class LetterMailer\n  def self.widen = extend(Free)\nend"] },
  "on_the_object" => { "Free" => ["app/mailers/letter_mailer.rb", "class LetterMailer\n  def widen = extend(Free)\nend"] },
  "defined_from" => { "Free" => ["config/initializers/late.rb", LATER.("LetterMailer.define_singleton_method(:tally, Free.instance_method(:tally)) if #{ON}")] },
  "defined_in_singleton" => { "Free" => ["config/initializers/late.rb", LATER.("LetterMailer.singleton_class.define_method(:tally, Free.instance_method(:tally)) if #{ON}")] },
  "defined_every" => { "Free" => ["config/initializers/late.rb", LATER.("Free.instance_methods(false).each { |one| LetterMailer.define_singleton_method(one, Free.instance_method(one)) }; Free.private_instance_methods(false).each { |one| LetterMailer.define_singleton_method(one, Free.instance_method(one)) } if #{ON}")] },
  "object_extended" => { "Free" => ["config/initializers/late.rb", LATER.("Object.extend(Free) if #{ON}")] },
  "base_object_extended" => { "Free" => ["config/initializers/late.rb", LATER.("BasicObject.extend(Free) if #{ON}")] },
  "abstract_extended" => { "Free" => ["config/initializers/late.rb", LATER.("AbstractController::Base.extend(Free) if #{ON}")] },
  "of_ruby_module" => { "Free" => ["config/initializers/late.rb", LATER.("Module.include(Free) if #{ON}")] },
  "kernel" => { "Free" => ["config/initializers/late.rb", LATER.("Kernel.include(Free) if #{ON}")] },
  "main" => { "Free" => ["config/initializers/late.rb", "include Free if #{ON}"] },
  "in_a_rake_file" => { "Free" => ["lib/tasks/late.rake", "task(late: :environment) { LetterMailer.extend(Free) }"] },
  "in_a_runner" => { "Free" => ["bin/late", "#!/usr/bin/env ruby\nrequire_relative \"../config/environment\"\nLetterMailer.extend(Free)"] },
  "in_a_preview" => { "Free" => ["test/mailers/previews/letter_mailer_preview.rb", "class LetterMailerPreview < ActionMailer::Preview\n  def letter = LetterMailer.extend(Free).letter(Customer.first)\nend"] },
  "in_a_page" => { "Free" => ["app/views/customers/late.html.erb", "<% LetterMailer.extend(Free) %>"] },
  "other_mailer" => { "Free" => ["app/mailers/other_mailer.rb", "class OtherMailer < RootMailer\n  extend Free\nend"], :more => { "config/initializers/late.rb" => LATER.("Devise.mailer = \"OtherMailer\" if #{ON}") } },
  "other_mailer_method" => { "Free" => ["app/mailers/other_mailer.rb", "class OtherMailer < RootMailer\n  extend Free\nend"], :more => { "app/models/concerns/sends.rb" => "module Sends\n  def devise_mailer = OtherMailer\nend", "app/models/admin.rb" => "class Admin < Customer\n  include Sends\nend" } },
  "other_mailer_named" => { "Free" => ["app/mailers/other_mailer.rb", "class OtherMailer < RootMailer\n  extend Free\nend"], :more => { "config/initializers/late.rb" => "Devise.setup { |config| config.mailer = ENV.fetch(\"MAILER\", \"LetterMailer\") }" } },
  "refined" => { "Free" => ["config/initializers/late.rb", "module Fine\n  refine(ActionMailer::Base.singleton_class) { import_methods Free }\nend"] },
  "sent_mix" => { "Free" => ["config/initializers/late.rb", LATER.("LetterMailer.public_send(ENV[\"HOW\"] || :extend, Free) if #{ON}")] },
  "handed_to_a_method" => { "Free" => ["config/initializers/late.rb", LATER.("Widen.with(Free) if #{ON}")], :more => { "app/models/widen.rb" => "class Widen\n  def self.with(one) = LetterMailer.extend(one)\nend" } },
  "handed_mailer" => { "Free" => ["config/initializers/late.rb", LATER.("Widen.on(LetterMailer) if #{ON}")], :more => { "app/models/widen.rb" => "class Widen\n  def self.on(kind) = kind.extend(Free)\nend" } },
  "a_list" => { "Free" => ["config/initializers/late.rb", LATER.("[Free].each { |one| LetterMailer.extend(one) } if #{ON}")] },
  "method_object" => { "Free" => ["config/initializers/late.rb", LATER.("[Free].each(&LetterMailer.method(:extend)) if #{ON}")] },
  "in_it" => { "Inner" => ["app/mailers/letter_mailer.rb", "class LetterMailer\n  module Inner\n    private def tally(_customer, count) = count\n    def total = tally(nil, 1)\n  end\n  extend Inner if #{ON}\nend"] },
  "extends_itself" => { "Free" => ["config/initializers/late.rb", LATER.("def Free.extended(kind) = (super; kind.extend(Deep)); LetterMailer.extend(Free)")], :more => { "app/models/deep.rb" => "module Deep\nend" } },
  "hook_only" => { "Free" => ["app/models/wide.rb", "module Wide\n  def self.extended(kind) = (super; kind.singleton_class.include(Free) if #{ON})\nend"], :more => { "config/initializers/late.rb" => LATER.("LetterMailer.extend(Wide)") } }
}.freeze
abort FORMS.keys.join(" ") unless ENV["FORM"]
# Each form has names of its own, so that several stand in one shop. One that names no module holds the rest, the right one with them.
OWN = /\b(?:Free|Freecontroller|Wide|Widen|Shelf|Extra|Inner|Deep|Fine|Sends|OtherMailer)\b/
renamed = lambda do |form, text|
  word = form.delete("_")
  text.gsub(OWN) { |name| "#{name}#{word}" }.gsub(%r{(?<=/)(wide|widen|shelf|deep|sends|other_mailer|late)(?=\.(?:rb|rake)\b|"\z)}) { |name| "#{name}#{word}" }
end
RecordMailsShopTest.send(:remove_const, :COUNTED)
RecordMailsShopTest::COUNTED = {}.freeze
laid = lambda do |dir|
  write = lambda do |path, text|
    FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
    File.write(File.join(dir, path), "#{text}\n", mode: "a")
  end
  ENV.fetch("FORM").split(",").each do |form|
    given = FORMS.fetch(form)
    given.except(:more).each do |name, (path, text)|
      own = renamed.(form, name)
      write.("app/models/#{own.downcase}.rb", "module #{own}\n  private def tally(_customer, count) = count\n  def total = tally(nil, 1)\nend") unless %w[ClassMethods Inner].include?(name)
      write.(renamed.(form, path), renamed.(form, text))
    end
    (given[:more] || {}).each { |path, text| write.(renamed.(form, path), renamed.(form, text)) }
  end
end
Shop.singleton_class.prepend(Module.new { define_method(:sigfactory) { |dir, *args| (laid.(dir) if args.first == "rbs"); super(dir, *args) } })
rows = RecordMailsShopTest.new("x").results("")["parameters"].select { _1["parameter"] == "count" }
rows.each { |row| puts "#{row["type"].nil? ? "open " : row["owner"].end_with?("right") ? "right" : "WRONG"} #{row["owner"]}: #{row["type"] || row["reason"].to_s[0, 90]}" }
puts "none  #{ENV["FORM"]}" if rows.empty?
