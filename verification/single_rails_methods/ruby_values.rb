# frozen_string_literal: true

# What Rails 8.1 gives where something stands in for a value that a typed method reads. Run it
# in a Rails app with bin/rails runner; each row prints the class of the value.
def t(n) = (v = yield; puts "#{n}: #{v.class} #{v.inspect[0,90]}") rescue puts("#{n}: RAISED #{$!.class} #{$!.message[0,90]}")
P = ActionController::Parameters
class LoudHash < ActiveSupport::HashWithIndifferentAccess
  def key?(k) = "yes"
  def to_s = :loud
end
class PlainLoud < Hash
  def with_indifferent_access = LoudHash.new(self)
end
t("params of a HWIA subclass key?") { P.new(LoudHash.new("a" => 1)).key?(:a) }
t("params of a HWIA subclass include?") { P.new(LoudHash.new("a" => 1)).include?(:a) }
t("params of a HWIA subclass to_s") { P.new(LoudHash.new("a" => 1)).to_s }
t("params of a Hash subclass key?") { P.new(PlainLoud.new.merge("a" => 1)).key?(:a) }
t("to_h of a HWIA subclass") { P.new(LoudHash.new("a" => 1)).permit!.to_h }
class Titled < ActiveSupport::HashWithIndifferentAccess; def with_indifferent_access = [1]; end
t("to_h, HWIA subclass with own w_i_a") { P.new(Titled.new).permit!.to_h }
t("to_h with block") { P.new(a: 1).permit!.to_h { |k, v| [k.to_sym, v] } }
t("to_h block odd") { P.new(a: 1).permit!.to_h { |k, v| k } }
v = ActionController::Base.helpers
class Marked < String; def html_safe? = true; def to_s = self; end
t("capture of a String subclass, html_safe? true") { v.capture { Marked.new("a") } }
class Marked2 < String; def html_safe = :odd; end
t("capture of a String subclass with own html_safe") { v.capture { Marked2.new("a") } }
class Marked3 < String; def html_safe = :odd; def html_safe? = true; def to_s = self; end
t("capture, String subclass safe and to_s self") { v.capture { Marked3.new("a") } }
class Marked4 < String; def to_s = :x; end
t("capture, to_s a symbol") { v.capture { Marked4.new("a") } }
class OwnBuffer < ActionView::OutputBuffer; def to_s = :own; end
t("capture, own OutputBuffer") { v.capture { OwnBuffer.new } }
t("capture of a number") { v.capture { 5 } }
old = ActionView::Base.safe_list_sanitizer
{ "Struct" => Struct.new(:html_safe).new(:odd), "OpenStruct" => (require "ostruct"; OpenStruct.new(html_safe: :odd)), "false" => false, "number" => 5, "array" => [1] }.each do |n, o|
  s = Object.new; s.define_singleton_method(:sanitize) { |*| o }
  ActionView::Base.safe_list_sanitizer = s
  t("sanitize gives #{n}") { ActionView::Base.empty.sanitize("a") }
end
ActionView::Base.safe_list_sanitizer = old
%w[format test open class display then tap presence try method with to_json in? hash p select attributes name id size open system object_id send].each { |n| t("tag.#{n}") { v.tag.public_send(n) } }
SU = ActiveSupport::SecurityUtils
t("secure_compare chars") { SU.secure_compare("a".mb_chars, "a") }
t("secure_compare nil") { SU.secure_compare(nil, "a") }
t("secure_compare sym") { SU.secure_compare(:a, "a") }
t("secure_compare Pathname") { SU.secure_compare(Pathname("a"), "a") }
t("secure_compare int") { SU.secure_compare(1, 1) }
F = ActiveStorage::Filename rescue nil
if F
  t("filename sym") { F.new(:a).to_s }; t("filename of a filename") { F.new(F.new("a")).to_s }; t("filename safe") { F.new("a.b".html_safe).sanitized }; t("base") { F.new("a.b".html_safe).base }; t("chars") { F.new("a.b".mb_chars).sanitized }
end
class Note1 < ActiveRecord::Base; end rescue nil
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define { create_table(:notes) { |t| t.string :diff; t.text :data }; }
class A1 < ActiveRecord::Base; self.table_name = "notes"; alias_attribute :changes, :diff; end
t("alias_attribute changes") { A1.new(diff: "x").changes }
t("alias_attribute saved") { a = A1.create!(diff: "x"); a.changes }
class A2 < ActiveRecord::Base; self.table_name = "notes"; alias_attribute :saved_changes, :diff; end
t("alias_attribute saved_changes") { A2.create!(diff: "x").saved_changes }
class A2b < ActiveRecord::Base; self.table_name = "notes"; alias_attribute :previous_changes, :diff; end
t("alias_attribute previous_changes") { A2b.create!(diff: "x").previous_changes }
class A3 < ActiveRecord::Base; self.table_name = "notes"; store_accessor :data, :changes, coder: JSON; end rescue p $!
class A4 < ActiveRecord::Base; self.table_name = "notes"; store :data, accessors: [:changes], coder: JSON; end
t("store accessor changes") { A4.new(changes: "x").changes }
class A5 < ActiveRecord::Base; self.table_name = "notes"; attribute :changes, :string; end
t("attribute changes") { A5.new(changes: "x").changes }
t("has_many changes") { class A6 < ActiveRecord::Base; self.table_name = "notes"; has_many :changes; end; A6.new.changes }
class A7 < ActiveRecord::Base; self.table_name = "notes"; end
r = A7.new(diff: "a")
t("changes") { r.changes }; r.save!; t("saved_changes") { r.saved_changes }; t("becomes") { r.becomes(A7).saved_changes }; t("dup") { r.dup.saved_changes }; t("marshal") { Marshal.load(Marshal.dump(r)).saved_changes }
t("destroyed") { r.destroy; r.previous_changes }; t("frozen") { r.changes }
t("select changes") { A7.create!(diff: "q"); A7.select("diff AS changes").first.changes }
t("count_by_sql null") { A7.count_by_sql("select null") }; t("inf") { A7.count_by_sql("select 9e999") }
rs = ActionDispatch::Routing::RouteSet.new; rs.draw { get "/a/:id", to: "a#b", constraints: ->(q) { q.path_parameters = nil; true } }
t("constraint nil") { rs.recognize_path("/a/1") }
rs = ActionDispatch::Routing::RouteSet.new; rs.draw { get "/a/:id", to: "a#b"; mount ->(e) { [200, {}, []] } => "/r"; get "/z", to: redirect("/a/1") }
t("rec") { rs.recognize_path("/a/1") }; t("rack app") { rs.recognize_path("/r/1") }; t("redirect") { rs.recognize_path("/z") }

class LoudHash < ActiveSupport::HashWithIndifferentAccess; def include?(k) = "yes"; end
q = ActionController::Parameters.new(LoudHash.new("a" => 1))
%i[include? key? has_key? member?].each { |m| t(m) { q.send(m, :a) } }
h = { a: 1 }.with_indifferent_access
def h.include?(k) = "yes"
%i[include? key?].each { |m| t("one hash #{m}") { ActionController::Parameters.new(h).send(m, :a) } }
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define { create_table(:notes) { |t| t.string :diff } }
class A7 < ActiveRecord::Base; self.table_name = "notes"; end
ActiveModel::NullMutationTracker.instance.define_singleton_method(:changes) { 5 }
t("tracker") { A7.new.saved_changes }
class Late < ActionController::Base; def self.r = 1; end
class C1 < ActiveModel::AttributeMutationTracker; end
class ActiveModel::NullMutationTracker; def changes = 6; end
t("tracker reopened") { A7.new.previous_changes }
