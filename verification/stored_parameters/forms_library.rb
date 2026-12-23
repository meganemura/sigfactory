# Ways a library runs a def by a name
# that the text spells in another form.
g = lambda do |mid, more = "", rest = "", files = nil, base: "", run: nil|
  code = "class CASE#{base}\n  class << self\n    attr_accessor :nowCASE\n  end\n  def goCASE(x)\n    self.class.nowCASE = itself\n    @x = x\n    unless @done\n      @done = true\n      #{mid}\n    end\n    @x.name\n  end\n#{more.gsub(/^(?=.)/, "  ")}end\n"
  ["CASE#goCASE", code + rest, run || "CASE.new.goCASE(value)", files]
end
AM = " \n  include ActiveModel::API"
FORMS = {
  "D control" => g.("1"),
  "D control, caught" => g.("goCASE(Named.new)"),
  "D control, model" => g.("1", base: AM),
  "D class method_missing" => g.("CASE.goCASE(Named.new)", "def self.method_missing(name, ...) = nowCASE.public_send(name, ...)\ndef self.respond_to_missing?(*) = true\n"),
  "D current attributes" => g.("CASE.goCASE(Named.new)", base: " < ActiveSupport::CurrentAttributes", run: "CASE.instance.instance_variable_set(:@done, nil); CASE.goCASE(value)"),
  "D job perform_now" => g.("CASEJob.perform_now", "", "class CASEJob < ActiveJob::Base\n  def perform = CASE.nowCASE.goCASE(Named.new)\nend\n"),
  "D job perform_later inline" => g.("CASEJob.perform_now(1)", "", "class CASEJob < ActiveJob::Base\n  def perform(_id) = helpCASE\n  def helpCASE = CASE.nowCASE.goCASE(Named.new)\nend\n"),
  "D mailer" => g.("CASEMail.doneCASE.deliver_now", "", "class CASEMail < ActionMailer::Base\n  def doneCASE\n    CASE.nowCASE.goCASE(Named.new)\n    mail(to: \"a@b.c\", from: \"a@b.c\", subject: \"s\", body: \"b\")\n  end\nend\n", run: "ActionMailer::Base.delivery_method = :test; CASE.new.goCASE(value)"),
  "D other new" => g.("CASEKit.new", "", "class CASEKit\n  def initialize = CASE.nowCASE.goCASE(Named.new)\nend\n"),
  "D a constant of an app class's name" => g.("CASEB::KitCASE.goCASE(Named.new)", "", "module CASEA\n  class KitCASE\n  end\nend\nmodule CASEB\n  KitCASE = CASE.new\nend\n", run: "CASEB::KitCASE.instance_variable_set(:@done, nil); CASEB::KitCASE.goCASE(value)"),
  "D assign_attributes key" => g.("assign_attributes(doneCASE: true)", "def doneCASE=(_v)\n  goCASE(Named.new)\nend\n", base: AM),
  "D assign_attributes string key" => g.("assign_attributes(\"doneCASE\" => true)", "def doneCASE=(_v)\n  goCASE(Named.new)\nend\n", base: AM),
  "D attributes= key" => g.("self.attributes = { doneCASE: true }", "def doneCASE=(_v)\n  goCASE(Named.new)\nend\n", base: AM),
  "D model update key" => g.("CASE.nowCASE.assign_attributes(doneCASE: true)", "def doneCASE=(_v)\n  goCASE(Named.new)\nend\n", base: " < ApplicationRecord\n  self.table_name = \"customers\""),
  "D model save callback" => g.("valid?", "validate :chkCASE\ndef chkCASE = goCASE(Named.new)\n", base: AM),
  "D validates reader" => g.("valid?", "validates :nickCASE, presence: true\ndef nickCASE\n  goCASE(Named.new)\n  \"a\"\nend\n", base: AM),
  "D validate_each" => g.("valid?", "validates :nickCASE, chkCASE: true\ndef nickCASE = 1\n", "class ChkCASEValidator < ActiveModel::EachValidator\n  def validate_each(r, _a, _v) = r.goCASE(Named.new)\nend\n", {"app/models/chk_CASE_validator.rb" => "class ChkCASEValidator < ActiveModel::EachValidator\n  def validate_each(r, _a, _v) = r.goCASE(Named.new)\nend\n"}, base: AM),
  "D validates_with" => g.("valid?", "validates_with CASECheck\n", "class CASECheck < ActiveModel::Validator\n  def validate(r) = r.goCASE(Named.new)\nend\n", base: AM),
  "D to_param by a library" => g.("[itself].to_param", "def to_param\n  goCASE(Named.new)\n  \"1\"\nend\n"),
  "D as_json by a library" => g.("[itself].to_json", "def as_json(*)\n  goCASE(Named.new)\n  {}\nend\n"),
  "D attributes by a library" => g.("serializable_hash", "include ActiveModel::Serialization\ndef attributes\n  goCASE(Named.new)\n  {}\nend\n"),
  "D persisted? by a library" => g.("to_key", "include ActiveModel::Conversion\ndef idCASE = 1\ndef id\n  goCASE(Named.new)\n  1\nend\n"),
  "D blank? empty?" => g.("itself.blank?", "def empty?\n  goCASE(Named.new)\n  true\nend\n"),
  "D to_s, name from a caller" => g.("\"\#{itself}\"", "def howCASE=(v)\n  @howCASE = v\nend\ndef to_s\n  send(@howCASE, Named.new) if @howCASE\n  \"\"\nend\n", "class CASEUse\n  def self.runCASE(v)\n    c = CASE.new\n    c.howCASE = :goCASE\n    c.goCASE(v)\n  end\nend\n", run: "CASEUse.runCASE(value)"),
  "D to_s, name from a hash key" => g.("\"\#{itself}\"", "HOWCASE = { goCASE: 1 }.freeze\ndef to_s\n  HOWCASE.each_key { |k| public_send(k, Named.new) }\n  \"\"\nend\n"),
  "D each, by Enumerable" => g.("first", "include Enumerable\ndef each\n  goCASE(Named.new)\n  yield 1\nend\n"),
  "D key into a DSL" => g.("startCASE", "def self.onCASE(**map) = map.each { |event, method| define_method(event) { public_send(method.to_s.sub(/_later/, \"\"), Named.new) } }\nonCASE startCASE: :goCASE_later\n"),
  "D key names the method" => g.("firedCASE", "def self.wireCASE(**map) = map.each { |name, event| define_method(event) { public_send(name, Named.new) } }\nwireCASE goCASE: :firedCASE\n"),
  "D key names, in a def" => g.("CASEBus.fireCASE", "", "class CASEBus\n  WIRES = { goCASE: 1 }.freeze\n  def self.fireCASE = WIRES.each_key { |k| CASE.nowCASE.public_send(k, Named.new) }\nend\n"),
  "D index or-write" => ["CASE#[]=", "class CASE\n  def [](_k) = nil\n  def []=(k, x)\n    @x = x\n    itself[2] ||= Named.new if k == 1\n    @x.name\n  end\nend\n", "CASE.new[1] = value", nil],
  "D index target" => ["CASE#[]=", "class CASE\n  def []=(k, x)\n    @x = x\n    itself[2], _ = Named.new, 1 if k == 1\n    @x.name\n  end\nend\n", "CASE.new[1] = value", nil],
  "D subscriber" => g.("ActiveSupport::Notifications.instrument(\"doneCASE.shopCASE\")", "", "class CASESub < ActiveSupport::Subscriber\n  def doneCASE(_e) = CASE.nowCASE.goCASE(Named.new)\n  attach_to :shopCASE\nend\n", run: "CASESub; CASE.new.goCASE(value)"),
  "D model create runs setter" => g.("CASERow.new(noteCASE: 1)", "", "class CASERow\n  include ActiveModel::API\n  def noteCASE=(_v)\n    CASE.nowCASE.goCASE(Named.new)\n  end\nend\n"),
  "D rescue_from" => g.("rescue_with_handler(ArgumentError.new)", "include ActiveSupport::Rescuable\nrescue_from ArgumentError, with: :fixCASE\ndef fixCASE = goCASE(Named.new)\n"),
  "D dry super" => g.("superCASE", "def superCASE = CASEKid.instance_method(:goCASE).bind_call(CASEKid.new, 1)\n", "class CASEKid < CASE\n  def goCASE(x) = CASE.nowCASE.superCASE2\nend\n"),
  "E template of a mailer" => ["CASEMail#noteCASE", "class CASEMail < ActionMailer::Base\n  def noteCASE(x)\n    @x = x\n    mail(to: \"a@b.c\", from: \"a@b.c\", subject: \"s\")\n  end\nend\n", "ActionMailer::Base.delivery_method = :test; CASEMail.noteCASE(value).deliver_now", {"app/views/CASE_mail/noteCASE.text.erb" => "<%= @x.name %>\n"}],
  "E render inline" => ["CASEMail#noteCASE", "class CASEMail < ActionMailer::Base\n  def noteCASE(x)\n    @x = x\n    mail(to: \"a@b.c\", from: \"a@b.c\", subject: \"s\") { |f| f.text { render(inline: \"<%= @x.name %>\") } }\n  end\nend\n", "ActionMailer::Base.delivery_method = :test; CASEMail.noteCASE(value).deliver_now", nil],
}
