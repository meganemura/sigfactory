src = File.read(File.expand_path("library_and_file_callers.rb", __dir__)); eval(src + "\n" + File.read(__FILE__).split("#--\n", 2).last); exit
#--
Dir["g/*"].each { File.delete(_1) unless _1.match?(%r{g/(e_(before_ship|after_ship|attribute)|a1_)}) }
recs = "class Rec < ApplicationRecord\n  self.table_name = \"coupons\"\n  extend ActiveModel::Callbacks\n  define_model_callbacks :ship\n%s  def ship = run_callbacks(:ship) { 1 }\nend\n"
st = ->(m, s = "") { "class Stamp\n  attr_reader :kept\n  def go(s = Stamp.new) = s.#{m}(1)\n  def #{m}(item) = @kept = item\nend\n" }
one = ->(n, line, files = {}, m: "before_ship", stamp: nil) { form(n, { "app/models/rec.rb" => format(recs, line), "app/models/stamp.rb" => stamp || st.(m) }.merge(files), "(Rec.new.ship; $st ||= Rec::STAMP; $st.kept.class)", "Stamp##{m}(item)") }
one.("h_set_callback", "  STAMP = Stamp.new\n  set_callback :ship, :before, STAMP\n")
one.("h_const_receiver", "  STAMP = Stamp.new\n", { "config/initializers/z.rb" => "Rails.application.config.to_prepare { Rec.before_ship(Rec::STAMP) }\n" })
one.("h_const_receiver_model", "  STAMP = Stamp.new\n  def self.wire(k = Rec) = k.before_ship(STAMP)\n  wire\n")
one.("h_send", "  STAMP = Stamp.new\n  public_send(:before_ship, STAMP)\n")
one.("h_symbols_and_object", "  STAMP = Stamp.new\n  before_ship :zed, STAMP, prepend: true\n  def zed = 1\n")
one.("h_local_symbol_or_object", "  STAMP = Stamp.new\n  [:zed, STAMP].each { |x| before_ship(x) }\n  def zed = 1\n")
one.("h_splat", "  STAMP = Stamp.new\n  before_ship(*[STAMP])\n")
one.("h_concern", "  STAMP = Stamp.new\n  include Wired\n", { "app/models/concerns/wired.rb" => "module Wired\n  extend ActiveSupport::Concern\n  included { before_ship self::STAMP }\nend\n" })
one.("h_around", "  STAMP = Stamp.new\n  around_ship STAMP\n", m: "around_ship", stamp: "class Stamp\n  attr_reader :kept\n  def go = around_ship(1) { 2 }\n  def around_ship(item) = (@kept = item; yield)\nend\n")
sfx = ->(n, line, m, call, files = {}) { form(n, { "app/models/rec.rb" => rec.("attr_reader :kept\n  #{line}\n  def go = #{m}(1)\n  def #{m}(name, *) = @kept = name") }.merge(files), "Rec.new.tap { |r| r.#{call} }.kept", "Rec##{m}(name)", '"code"') }
sfx.("i_prefix", "attribute_method_prefix \"zap_\"", "zap_attribute", "zap_code")
sfx.("i_affix", "attribute_method_affix prefix: \"zap_\", suffix: \"_out\"", "zap_attribute_out", "zap_code_out")
sfx.("i_symbol", "attribute_method_suffix :_zapped", "attribute_zapped", "code_zapped")
sfx.("i_receiver", "", "attribute_zapped", "code_zapped", { "config/initializers/z.rb" => "Rails.application.config.to_prepare { Rec.attribute_method_suffix(\"_zapped\") }\n" })
sfx.("i_params", "attribute_method_suffix \"_zapped\", parameters: false", "attribute_zapped", "code_zapped")
sfx.("i_constant", "SUF = \"_zapped\"\n  attribute_method_suffix SUF", "attribute_zapped", "code_zapped")
