# Each form in a shop of its own. SETUP makes one row.
H = "class Rec < ApplicationRecord\n  self.table_name = \"coupons\"\n  self.inheritance_column = nil\n%s\nend\n"
MK = "Rec.insert_all([{ id: 900, code: \"a\", percent: 1 }]) unless Rec.exists?(900)\n    "
F = {
  "r_control" => ["", "Rec.find(900).destroy", "Rec.new"],
  "r_freeze" => ["  def freeze = (super; :odd)", "Rec.find(900).destroy", ":odd"],
  "r_freeze_mod" => ["  include(Module.new { def freeze = (super; :odd) })", "Rec.find(900).destroy", ":odd"],
  "r_around" => ["  around_destroy ->(r, b) { b.call; :odd }", "Rec.find(900).destroy", ""],
  "r_run_callbacks" => ["  def run_callbacks(*) = (super; :odd)", "Rec.find(900).destroy", ":odd"],
  "r_run_destroy" => ["  def _run_destroy_callbacks(*) = (super; :odd)", "Rec.find(900).destroy", ":odd"],
  "r_transaction" => ["  def with_transaction_returning_status = (super; :odd)", "Rec.find(900).destroy", ":odd"],
  "r_destroy_later" => ["", "Rec.define_method(:destroy) { :odd }\n    Rec.find(900).destroy", ":odd"],
  "r_destroy_one" => ["", "r = Rec.find(900)\n    def r.destroy = :odd\n    r.destroy", ":odd"],
  "r_touch_row" => ["  def _touch_row(*) = :odd", "Rec.find(900).touch(:expires_on)", ""],
  "r_touch_cb" => ["  after_touch { :odd }", "Rec.find(900).touch(:expires_on)", ""],
  "r_touch_run" => ["  def _run_touch_callbacks = (yield; :odd)", "Rec.find(900).touch(:expires_on)", ":odd"],
  "r_touch_no" => ["  def no_touching? = true", "Rec.find(900).touch(:expires_on)", "nil"],
  "r_records_block" => ["", "Rec.all.extending { def records = [Customer.new] }.destroy_all", "[:odd]"],
  "r_records_scope" => ["  scope :odds, -> { all } do\n    def records = [Customer.new]\n  end", "Rec.odds.destroy_all", "[:odd]"],
  "r_records_scope_in" => ["  module Odd\n    def records = [ Customer.new ]\n  end\n  scope :odds, -> { extending(Odd) }", "Rec.odds.destroy_all", "[:odd]"],
  "r_records_default" => ["  module Odd\n    def records = [ Customer.new ]\n  end\n  default_scope { extending(Odd) }", "Rec.destroy_all", "[:odd]"],
  "r_records_all" => ["  module Odd\n    def records = [ Customer.new ]\n  end\n  def self.all = super.extending(Odd)", "Rec.destroy_all", "[:odd]"],
  "r_records_extend" => ["  module Odd\n    def records = [ Customer.new ]\n  end", "l = Rec.all\n    l.extend(Rec::Odd)\n    l.destroy_all", "[:odd]"],
  "r_records_base" => ["  module Odd\n    def records = [ Customer.new ]\n  end", "ActiveRecord::Relation.prepend(Rec::Odd)\n    Rec.all.destroy_all", "[:odd]"],
  "r_records_class" => ["  def self.records = [ Customer.new ]", "Rec.destroy_all", ""],
  "r_load" => ["", "Rec.all.extending { def load(*) = (super; @records = [Customer.new].freeze; self) }.destroy_all", ""],
  "r_instantiate" => ["  def self.instantiate(*) = Struct.new(:destroy).new(1)", "Rec.all.destroy_all", ""],
  "r_reset" => ["", "Rec.all.extending { def reset = :odd }.destroy_all", ""],
  "r_dall_class" => ["  def self.destroy_all = (super; :odd)", "Rec.all.destroy_all", ""],
  "r_dall_scope" => ["  scope :destroy_all, -> { all }", "Rec.all.destroy_all", ""],
  "r_with" => ["  def self.with(*) = :odd", "Rec.all.with(a: Rec.all)", ""],
  "r_with_ext" => ["", "Rec.all.extending { def with(*) = :odd }.with(a: 1)", ":odd"],
  "r_with_spawn" => ["", "Rec.all.extending { def spawn = [] }.with(a: Rec.all)", ""],
  "r_with_bang" => ["", "Rec.all.extending { def with!(*) = :odd }.with(a: Rec.all)", ":odd"],
  "r_concern" => ["  include RecOdd", "Rec.find(900).destroy", ":odd"],
  "r_paranoid" => ["  def destroy = update(percent: 2)", "Rec.find(900).destroy", "true"],
  "r_sub" => ["", "Low.find(900).destroy", ":odd"],
}
require "fileutils"; FileUtils.mkdir_p("rec")
F.each do |name, (body, call, value)|
  files = { "app/models/rec.rb" => format(H, body), "app/models/job_probe.rb" => "class JobProbe\n  def self.p1\n    #{MK}#{call}\n  end\nend\n" }
  files["app/models/concerns/rec_odd.rb"] = "module RecOdd\n  extend ActiveSupport::Concern\n  included do\n    before_destroy { true }\n    define_method(:destroy) { :odd }\n  end\nend\n" if name == "r_concern"
  files["app/models/low.rb"] = "class Low < Rec\n  def destroy = :odd\nend\n" if name == "r_sub"
  File.write("rec/#{name}_shop_cases.rb", "SHOP = { \"write\" => #{files.inspect} }.freeze\nCASES = [[#{name.inspect}, nil, #{(value.empty? || value.start_with?("Rec") ? "nil" : value).inspect}, \"JobProbe.p1\"]].freeze\n")
end
{ "s_save" => ["  def with_transaction_returning_status = (super; :odd)", "Rec.find(900).save", ":odd"], "s_save_cb" => ["  def _run_save_callbacks = (yield; :odd)", "Rec.find(900).save", ":odd"], "s_destroy_bang" => ["  def freeze = (super; :odd)", "Rec.find(900).destroy!", ":odd"], "s_touch_noargs" => ["  def touch(*) = (super; :odd)", "Rec.find(900).touch", ":odd"] }.each do |name, (body, call, value)|
  files = { "app/models/rec.rb" => format(H, body), "app/models/job_probe.rb" => "class JobProbe\n  def self.p1\n    #{MK}#{call}\n  end\nend\n" }
  FileUtils.mkdir_p("old"); File.write("old/#{name}_shop_cases.rb", "SHOP = { \"write\" => #{files.inspect} }.freeze\nCASES = [[#{name.inspect}, nil, #{value.inspect}, \"JobProbe.p1\"]].freeze\n")
end
