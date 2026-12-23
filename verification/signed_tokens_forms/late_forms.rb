# More forms, written after Base64 and the definitions of a token got a gate: Base64 changed in other ways, and
# relations that a text gives another find_by. Run in an empty folder; writes s/ as forms.rb does.
require "fileutils"; FileUtils.mkdir_p("s")
eval(File.read(File.join(__dir__, "forms.rb"))[/^REC = .*?(?=^shop\()/m], binding, "forms.rb")
ODD_TEXT = { "app/models/odd_text.rb" => "class OddText\n  def <<(_) = self\n  def to_str = \"x\"\nend\n",
             "app/models/odd_base.rb" => "module OddBase\n  def self.urlsafe_encode64(*, **) = OddText.new\n  def self.strict_encode64(*) = OddText.new\n  def urlsafe_encode64(*, **) = OddText.new\n  def strict_encode64(*) = OddText.new\nend\n" }.freeze
FIND = { "app/models/odd_find.rb" => "module OddFind\n  def find_by(*) = OddRow.new\n  def take(*) = OddRow.new\nend\n", "app/models/odd_row.rb" => "class OddRow\n  def id = 900\nend\n" }.freeze
late = ->(name, statement) { shop(name, "  def self.wire\n    #{statement}\n  end", "#{MK}Rec.wire\n    Rec.find(900).signed_id", ODD_TEXT) }
shop("h_none", "", S, ODD_TEXT)
late["h_prepend", "Base64.singleton_class.prepend(OddBase)"]
late["h_prepend_sclass", "class << Base64\n      prepend OddBase\n    end"]
late["h_sclass_def", "Base64.singleton_class.class_eval { def urlsafe_encode64(*, **) = OddText.new; def strict_encode64(*) = OddText.new }"]
late["h_define", "Base64.define_singleton_method(:urlsafe_encode64) { |*, **| OddText.new }\n    Base64.define_singleton_method(:strict_encode64) { |*| OddText.new }"]
late["h_define_loop", "%i[urlsafe_encode64 strict_encode64].each { |name| Base64.define_singleton_method(name) { |*, **| OddText.new } }"]
late["h_alias", "class << Base64\n      def odd(*, **) = OddText.new\n      alias_method :urlsafe_encode64, :odd\n      alias_method :strict_encode64, :odd\n    end"]
late["h_const_set", "Object.send(:remove_const, :Base64)\n    Object.const_set(:Base64, OddBase)"]
late["h_local", "b = Base64\n    b.singleton_class.prepend(OddBase)"]
late["h_each", "[Base64].each { |b| b.singleton_class.prepend(OddBase) }"]
late["h_eval", "Base64.instance_eval { def urlsafe_encode64(*, **) = OddText.new; def strict_encode64(*) = OddText.new }"]
find = ->(name, line, receiver, files = {}) { shop(name, line, "#{MK}#{receiver}.find_by_token_for(:visit, #{TOK})", FIND.merge(files)) }
find["i_none", "", "Rec.where(id: 900)"]
find["i_extending", "", "Rec.all.extending(OddFind)"]
find["i_scope_extending", "  scope :odds, -> { extending(OddFind) }", "Rec.odds"]
find["i_default_scope", "  default_scope { extending(OddFind) }", "Rec"]
find["i_extend", "", "Rec.all.tap { |all| all.extend(OddFind) }"]
find["i_merge", "  scope :odds, -> { extending(OddFind) }", "Rec.where(id: 900).merge(Rec.odds)"]
find["i_relation_class", "", "Rec.all", { "config/initializers/h.rb" => "Rails.application.config.to_prepare { Rec.const_get(:ActiveRecord_Relation).prepend(OddFind) }\n" }]
find["i_relation", "", "Rec.all", { "config/initializers/h.rb" => "ActiveSupport.on_load(:active_record) { ActiveRecord::Relation.prepend(OddFind) }\n" }]
find["i_relation_later", "  def self.wire = ActiveRecord::Relation.prepend(OddFind)", "(Rec.wire; Rec.all)"]
find["i_object", "", "Rec.all.tap { |all| def all.find_by(*) = OddRow.new }"]
find["i_resolve_later", "  def self.wire = ActiveRecord::TokenFor.const_get(:TokenDefinition).prepend(OddResolve)", "(Rec.wire; Rec.all)", { "app/models/odd_resolve.rb" => "module OddResolve\n  def resolve_token(*) = OddRow.new\nend\n" }]
holder = ->(tail) { { "app/models/holder.rb" => "class Holder < ApplicationRecord\n  self.table_name = \"coupons\"\n  has_many :recs, #{tail}\nend\n" } }
keys = "class_name: \"Rec\", foreign_key: :percent, primary_key: :percent"
find["i_many", "", "Holder.find(900).recs", holder[keys]]
find["i_many_block", "", "Holder.find(900).recs", holder["#{keys} do\n    def find_by(*) = OddRow.new\n  end"]]
find["i_many_extend", "", "Holder.find(900).recs", holder["-> { extending(OddFind) }, #{keys}"]]
# With no def of an encoder's name beside the statement, since such a def alone takes the type.
TEXT_ALONE = { "app/models/odd_text.rb" => ODD_TEXT.fetch("app/models/odd_text.rb"), "app/models/odd_answer.rb" => "module OddAnswer\n  def self.method_missing(*, **) = OddText.new\n  def self.respond_to_missing?(*) = true\nend\n" }.freeze
bare = ->(name, statement) { shop(name, "  def self.wire\n    #{statement}\n  end", "#{MK}Rec.wire\n    Rec.find(900).signed_id", TEXT_ALONE) }
bare["j_none", "1"]
bare["j_define", "Base64.define_singleton_method(:urlsafe_encode64) { |*, **| OddText.new }\n    Base64.define_singleton_method(:strict_encode64) { |*| OddText.new }"]
bare["j_define_loop", "%i[urlsafe_encode64 strict_encode64].each { |name| Base64.define_singleton_method(name) { |*, **| OddText.new } }"]
bare["j_alias", "class << Base64\n      def odd(*, **) = OddText.new\n      alias_method :urlsafe_encode64, :odd\n      alias_method :strict_encode64, :odd\n    end"]
bare["j_const_set", "Object.send(:remove_const, :Base64)\n    Object.const_set(:Base64, OddAnswer)"]
bare["j_undef", "Base64.singleton_class.send(:remove_method, :urlsafe_encode64, :strict_encode64)\n    def Base64.method_missing(*, **) = OddText.new"]
bare["j_every", "Base64.singleton_methods.each { |name| Base64.define_singleton_method(name) { |*, **| OddText.new } }"]
# The same gap in the finders that main types already.
shop("n_many_find_by", "", "#{MK}Holder.find(900).recs.find_by(id: 900)", FIND.merge(holder["#{keys} do\n    def find_by(*) = OddRow.new\n  end"]))
shop("n_many_signed", "", "#{MK}Holder.find(900).recs.find_signed(Rec.find(900).signed_id)", FIND.merge(holder["#{keys} do\n    def find_by(*) = OddRow.new\n  end"]))
