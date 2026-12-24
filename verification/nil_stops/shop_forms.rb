# frozen_string_literal: true

# ForeignClasses and NilStops in a booted shop, for shop_groups.rb of verification/constant_elements.
mine = "class Mine\n  def initialize(name)\n    @name = name\n  end\n\n  def zshown = @name\nend\n"
user = ->(call) { "class Qq\n  def zmade = Mine.new(\"a\").zshown\n  def zother = #{call}.zshown\nend\n" }
foreign = ->(name, call, files = {}) { [name, { "app/services/mine.rb" => mine, "app/services/qq.rb" => user[call] }.merge(files), "Qq"] }
job = ->(body, more = "") { "class Zjob < ActiveJob::Base\n#{body}\nend\n#{more}" }
teller = "class Qq\n  def initialize = @zcustomer = Customer.where(name: \"none\").first\n  def zrun = %sZRUN\nend\n"
nils = ->(name, body, run, files = {}) { [name, { "app/jobs/zjob.rb" => job[body], "app/services/qq.rb" => teller.sub("%s", "").sub("ZRUN", run) }.merge(files), "Qq"] }
mix = { "app/jobs/zmix.rb" => "module Zmix\n  def zfirst(zu) = zkeep(zu)\n  def zkeep(zu) = zu\nend\n" }
one = "  def perform(zu) = zfirst(zu)\n  def zfirst(zu) = zu.email"
[
  foreign["control of a foreign class", "Mine.new(\"b\")"],
  foreign["deprecate_constant", "Zold::Runner.new(5)", { "app/services/zold.rb" => "module Zold\n  include ActiveSupport::Deprecation::DeprecatedConstantAccessor\n  deprecate_constant \"Runner\", \"::Mine\", deprecator: ActiveSupport::Deprecation.new(\"1\", \"a\")\nend\n" }],
  foreign["a library's helper with const_set", "Zlib::Runner.new(5)", { "app/services/zlib.rb" => "module Zlib\nend\n", "config/initializers/zz.rb" => "Rails.application.config.to_prepare { ActiveSupport::Dependencies.then { Zlib.const_set(\"Run\" + \"ner\", Mine) } }\n" }],
  foreign["Struct's own constant", "Struct::Runner.new(5)", { "config/initializers/zz.rb" => "Struct.new(\"Runner\", :zshown)\n" }],
  nils["control of nil", "  def perform(zu)\n    zu.email\n    zu\n  end", "Zjob.new.perform(@zcustomer)"],
  nils["a class made below with a module", one, "Class.new(Zjob) { include Zmix }.new.perform(@zcustomer)", mix],
  nils["a singleton class's include", one, "Zjob.new.tap { |j| j.singleton_class.include(Zmix) }.perform(@zcustomer)", mix],
  nils["extend", one, "Zjob.new.extend(Zmix).perform(@zcustomer)", mix],
  ["right code, a guard by hand", { "app/jobs/zjob.rb" => job["  def perform(zu)\n    zu.email\n    1\n  end"], "app/services/qq.rb" => "class Qq\n  def zload = @zcustomer = Customer.first\n  def zrun\n    zload\n    return 0 unless zready?\n\n    Zjob.new.perform(@zcustomer)\n  end\n  def zready? = !@zcustomer.nil?\nend\n" }, "Qq"],
  ["right code, a mailer", { "app/mailers/zmailer.rb" => "class Zmailer < ActionMailer::Base\n  def zhello(zu)\n    mail(to: zu.email, body: \"a\")\n  end\nend\n", "app/services/qq.rb" => "class Qq\n  def zload = @zcustomer = Customer.first\n  def zrun\n    zload\n    Zmailer.zhello(@zcustomer) if zready?\n    1\n  end\n  def zready? = !@zcustomer.nil?\nend\n" }, "Qq"],
  ["right code, a loaded row", { "app/services/zprint.rb" => "class Zprint\n  def zput(zu) = zu.email.to_s\nend\n", "app/services/qq.rb" => "class Qq\n  def zload = @zcustomer = Customer.first\n  def zrun\n    zload\n    Zprint.new.zput(@zcustomer) unless @zcustomer.nil?\n  end\nend\n" }, "Qq"]
]
