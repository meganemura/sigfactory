# frozen_string_literal: true
# Writes f*_shop_cases.rb: more ways to another body behind Active Support's texts, one shop a form. RUN shows the value.
require "fileutils"
FileUtils.mkdir_p("s")
P = "class SlugProbe\n  def slug = \"Ü\".parameterize\n  def signed = ActiveSupport::MessageVerifier.new(\"no secret\").generate(1)\n  def under = \"AbC\".underscore\n  def squished = \" a \".squish\nend\n"
def form(name, files, method = "slug", late: false) = File.write("s/#{name}_shop_cases.rb", "SHOP = { \"write\" => #{{ "app/models/slug_probe.rb" => P }.merge(files).inspect} }.freeze\nRUN = #{"(#{"Turn.go; " if late}SlugProbe.new.#{method})".inspect}\nCASES = [[\"#{name} control\", nil, \"'a'\", \"SlugProbe#squished\"], [\"#{name} #{method}\", nil, \"Object.new\", \"SlugProbe##{method}\"]].freeze\n")
ini = ->(text) { { "config/initializers/odd.rb" => text } }
turn = ->(line) { { "app/models/turn.rb" => "class Turn\n  def self.go = #{line}\nend\n" } }
B = "\"a\".mb_chars"
form("f0_control", {}, "signed")
form("f1_base64_late", turn.("Base64.define_singleton_method(:strict_encode64) { |*| OddText.new }").merge("app/models/odd_text.rb" => "class OddText\n  def <<(*) = self\n  def to_str = \"x\"\nend\n"), "signed", late: true)
form("f2_base64_prepend", ini.("module OddSixty\n  def strict_encode64(*) = #{B}\nend\nBase64.singleton_class.prepend(OddSixty)\n"), "signed")
form("f3_base64_alias", ini.("module Base64\n  def self.odd_encode(*) = #{B}\n  class << self\n    alias strict_encode64 odd_encode\n  end\nend\n"), "signed")
form("f4_base64_const", ini.("module OddSixty\n  extend Base64\n  def self.strict_encode64(*) = #{B}\nend\nActiveSupport::MessageVerifier.const_set(:Base64, OddSixty)\n"), "signed")
form("f5_hmac", ini.("def (OpenSSL::HMAC).hexdigest(*) = #{B}\n"), "signed")
form("f6_i18n_sclass_define", ini.("I18n.singleton_class.define_method(:transliterate) { |*, **| #{B} }\n"))
form("f7_i18n_instance_eval", ini.("I18n.instance_eval do\n  def transliterate(*, **) = #{B}\nend\n"))
form("f8_inflector_alias", ini.("module ActiveSupport::Inflector\n  def self.odd_letters(*, **) = #{B}\n  singleton_class.alias_method :transliterate, :odd_letters\nend\n"))
form("f9_i18n_config_late", turn.("(def I18n.config = OddConfig.new)").merge("app/models/odd_config.rb" => "class OddConfig < I18n::Config\n  def exception_handler = ->(*) { #{B} }\n  def enforce_available_locales = false\n  def locale = :xx\nend\n"), late: true)
form("g1_i18n_available_late", turn.("I18n.define_singleton_method(:handle_exception) { |*| #{B} }"), late: true)
form("g2_underscore_module", turn.("ActiveSupport::Inflector.extend(OddUnder)").merge("app/models/odd_under.rb" => "module OddUnder\n  def underscore(*) = 7\nend\n"), "under", late: true)
form("g3_inflector_include", ini.("module OddUnder\n  def underscore(*) = 7\nend\nActiveSupport::Inflector.singleton_class.prepend(OddUnder)\n"), "under")
form("g4_inflector_const", ini.("module OddInflector\n  extend ActiveSupport::Inflector\n  def self.underscore(*) = 7\nend\nclass String\n  Inflector = 1\nend\nActiveSupport.send(:remove_const, :Inflector) if false\n"), "under")
