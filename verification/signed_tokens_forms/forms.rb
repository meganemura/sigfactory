# Forms against signed_id, generate_token_for, find_by_token_for and its form with !. Writes s/, one shop a form.
require "fileutils"; FileUtils.mkdir_p("s")
REC = "class Rec < ApplicationRecord\n  self.table_name = \"coupons\"\n  self.inheritance_column = nil\n  generates_token_for :visit\n%s\nend\n"
MK = "Rec.insert_all([{ id: 900, code: \"a\", percent: 1 }]) unless Rec.exists?(900)\n    "
TOK = "Rec.find(900).generate_token_for(:visit)"
S = "#{MK}Rec.find(900).signed_id"; G = "#{MK}#{TOK}"
B = "#{MK}Rec.find_by_token_for!(:visit, #{TOK})"; F = "#{MK}Rec.find_by_token_for(:visit, #{TOK})"
def shop(name, line, body, files = {})
  probe = "class TokProbe\n  def self.p1\n    #{body}\n  end\n  def self.c1 = Customer.count\nend\n"
  File.write("s/#{name}_shop_cases.rb", "SHOP = { \"write\" => #{{ "app/models/rec.rb" => format(REC, line), "app/models/tok_probe.rb" => probe }.merge(files).inspect} }.freeze\nRUN = \"TokProbe.p1\"\nCASES = [[#{name.inspect}, nil, \":odd\", \"TokProbe.p1\"]].freeze\n")
end
shop("c_signed", "", S); shop("c_token", "", G); shop("c_find", "", F); shop("c_find_bang", "", B)
shop("c_find_none", "", "#{MK}Rec.find_by_token_for(:visit, \"zed\")")
shop("c_find_assoc", "", "#{MK}Rec.where(id: 900).find_by_token_for!(:visit, #{TOK})")
odd = "class OddText\n  def <<(_) = self\n  def to_str = \"x\"\nend\n"
b64 = ->(t) { { "app/models/odd_text.rb" => odd, "config/initializers/b64.rb" => t } }
shop("s_base64_def", "", S, b64["require \"base64\"\ndef Base64.urlsafe_encode64(*, **) = OddText.new\ndef Base64.strict_encode64(*) = OddText.new\n"])
shop("s_base64_module", "", S, b64["require \"base64\"\nmodule Base64\n  module_function\n  def urlsafe_encode64(*, **) = OddText.new\n  def strict_encode64(*) = OddText.new\nend\n"])
shop("s_base64_prepend", "", S, b64["require \"base64\"\nmodule OddB\n  def urlsafe_encode64(*, **) = OddText.new\n  def strict_encode64(*) = OddText.new\nend\nBase64.singleton_class.prepend(OddB)\n"])
shop("g_base64_later", "", "#{MK}Rec.wire; #{TOK}", { "app/models/odd_text.rb" => odd }) ; File.write("s/g_base64_later_shop_cases.rb", File.read("s/g_base64_later_shop_cases.rb").sub("generates_token_for :visit\\n", "generates_token_for :visit\\n  def self.wire = Base64.define_singleton_method(:strict_encode64) { |*| OddText.new } && Base64.define_singleton_method(:urlsafe_encode64) { |*, **| OddText.new }\\n"))
shop("s_codec", "", S, b64["ActiveSupport::Messages::Codec.class_eval { private def encode(*, **) = OddText.new }\n"])
shop("s_hmac", "", S, { "config/initializers/h.rb" => "def (OpenSSL::HMAC).hexdigest(*) = 65\n" })
shop("s_string_plus", "", S, { "config/initializers/h.rb" => "class String\n  alias plain_push <<\n  def <<(x) = x == \"--\" ? OddText.new : plain_push(x)\nend\n", "app/models/odd_text.rb" => odd })
shop("s_concern", "  include Signs", S, { "app/models/concerns/signs.rb" => "module Signs\n  def signed_id(**) = :odd\nend\n" })
shop("s_app_record", "", S, { "config/initializers/h.rb" => "ActiveSupport.on_load(:active_record) { include(Module.new { def signed_id(**) = :odd }) }\n" })
shop("s_signed_module", "", S, { "config/initializers/h.rb" => "ActiveSupport.on_load(:active_record) { ActiveRecord::SignedId.prepend(Module.new { def signed_id(**) = :odd }) }\n" })
shop("s_private_singleton", "", S, { "config/initializers/h.rb" => "Rails.application.config.after_initialize do\n  v = Rails.application.send(%w[message veri].join(\"_\") + \"fiers\")[\"active_record/signed_id\"]\n  class << v\n    private def create_message(*, **) = :odd\n  end\nend\n" })
shop("g_generate", "  def self.wire = 1", G, { "config/initializers/h.rb" => "ActiveSupport.on_load(:active_record) { ActiveRecord::TokenFor.module_eval { def generate_token_for(_) = :odd } }\n" })
shop("g_definition_later", "  def self.wire = Rec.send(%w[token definitions].join(\"_\")).values.each { |d| d.define_singleton_method(:generate_token) { |_| :odd } }", "#{MK}Rec.wire\n    #{TOK}")
shop("g_struct_reader", "", G, { "config/initializers/h.rb" => "class Struct\n  def generate_token(_) = :odd\nend\n" })
shop("g_verifier_reader", "  def self.generates_token_for(purpose, **) = super\n  generates_token_for :zed", G)
# The finders
shop("f_class_find_by", "  def self.find_by(*) = :odd", F)
shop("f_class_find", "  def self.find(*) = Struct.new(:id).new(900)", "Rec.find_by_token_for!(:visit, \"x\") rescue :odd")
shop("f_all_extending", "  def self.all = super.extending(OddFind)", "#{MK}token = Rec.unscoped.where(id: 900).first.generate_token_for(:visit)\n    Rec.find_by_token_for(:visit, token)", { "app/models/odd_find.rb" => "module OddFind\n  def find_by(*) = OddRow.new\nend\n", "app/models/odd_row.rb" => "class OddRow\n  def id = 900\nend\n" })
shop("f_scope_extension", "  scope :odds, -> { all } do\n    def find_by(*) = OddRow.new\n  end", "#{MK}Rec.odds.find_by_token_for(:visit, #{TOK})", { "app/models/odd_row.rb" => "class OddRow\n  def id = 900\nend\n" })
shop("f_scope_find", "  scope :odds, -> { all } do\n    def find(*) = OddRow.new\n  end", "#{MK}Rec.odds.find_by_token_for!(:visit, #{TOK})", { "app/models/odd_row.rb" => "class OddRow\n  def id = 900\nend\n" })
shop("f_own", "  def self.find_by_token_for(*) = :odd", F)
shop("f_own_concern", "  extend Finds", B, { "app/models/concerns/finds.rb" => "module Finds\n  def find_by_token_for!(*) = :odd\nend\n" })
shop("f_own_on_relation", "  def self.find_by_token_for!(*) = :odd", "#{MK}Rec.where(id: 900).find_by_token_for!(:visit, #{TOK})")
shop("f_scope_own", "  scope :odds, -> { all } do\n    def find_by_token_for(*) = :odd\n  end", "#{MK}Rec.odds.find_by_token_for(:visit, \"x\")")
shop("f_resolve", "", F, { "config/initializers/h.rb" => "ActiveSupport.on_load(:active_record) { ActiveRecord::TokenFor::TokenDefinition.class_eval { def resolve_token(_) = :odd } }\n" })
shop("f_relation_methods", "", F, { "config/initializers/h.rb" => "ActiveSupport.on_load(:active_record) { ActiveRecord::TokenFor::RelationMethods.module_eval { def find_by_token_for(*) = :odd } }\n" })
shop("f_definitions", "  def self.token_definitions = { visit: OddDef.new }", "Rec.find_by_token_for(:visit, \"x\")", { "app/models/odd_def.rb" => "class OddDef\n  def resolve_token(_) = :odd\nend\n" })
shop("f_definitions_key", "  self.token_definitions = { visit: OddDef.new }", "Rec.find_by_token_for!(:visit, \"x\")", { "app/models/odd_def.rb" => "class OddDef\n  def resolve_token(_) = :odd\n  def generate_token(_) = :odd\nend\n" })
shop("f_sti", "  self.inheritance_column = \"code\"\n  def self.find_sti_class(_) = Low", "#{MK}Rec.find_by_token_for!(:visit, #{TOK}).class", { "app/models/low.rb" => "class Low < Rec\nend\n" })
shop("f_becomes", "  def self.instantiate(*) = OddRow.new", "#{MK}Rec.find_by_token_for(:visit, Rec.new(id: 900).generate_token_for(:visit))", { "app/models/odd_row.rb" => "class OddRow\n  def id = 900\n  def init_with_attributes(*) = self\nend\n" })
shop("f_partial_bang", "", "#{MK}Rec.find_by_token_for!(:visit, Rec.select(:code).first.generate_token_for(:visit)) rescue $!.class")
# The same gap in the finders that main types already.
shop("m_signed_scope", "  scope :odds, -> { all } do\n    def find_by(*) = OddRow.new\n  end", "#{MK}Rec.odds.find_signed(Rec.find(900).signed_id)", { "app/models/odd_row.rb" => "class OddRow\n  def id = 900\nend\n" })
shop("m_bang_scope", "  scope :odds, -> { all } do\n    def find_by(*) = OddRow.new\n  end", "#{MK}Rec.odds.find_by!(id: 900)", { "app/models/odd_row.rb" => "class OddRow\n  def id = 900\nend\n" })
shop("m_signed_verifier", "  def self.signed_id_verifier = OddDef.new\n  def self.find_by(*) = :odd", "Rec.find_signed(\"x\")", { "app/models/odd_def.rb" => "class OddDef\n  def verified(*, **) = 1\nend\n" })
