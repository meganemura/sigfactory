# frozen_string_literal: true

# A booted app: a file that the check leaves out and that the boot does not
# load defines the method again in ways that no class statement shows.
# [name, nil, run-time value, target]
FORMS = [
  ["control: apart", "class Apart0\n  def title0 = 1\nend", '"t"'], ["Class.new", "Class.new(Base1) { def title1 = 1 }"], ["define_method", "Base2.define_method(:title2) { 1 }"], ["send define_method", "Base3.send(:define_method, :title3) { 1 }"],
  ["const_get class_eval", "Object.const_get(:Base4).class_eval { def title4 = 1 }"], ["string class_eval", "Base5.class_eval(\"def title5 = 1\")"], ["object def", "LATE6 = Base6.new\ndef LATE6.title6 = 1"], ["object singleton", "LATE7 = Base7.new\nclass << LATE7\n  def title7 = 1\nend"],
  ["object extend", "module Loud8\n  def title8 = 1\nend\nLATE8 = Base8.new.extend(Loud8)"], ["alias_method", "Base9.alias_method(:title9, :object_id)"], ["attr_reader", "Base10.attr_reader(:title10)"], ["alias in class", "class Sub11 < Base11\n  def one = 1\n  alias title11 one\nend"],
  ["Struct parent", "Sub12 = Class.new(Base12)\nclass Sub12\n  def title12 = 1\nend"], ["alias constant", "K13 = Base13\nclass K13\n  def title13 = 1\nend"], ["alias constant parent", "K14 = Base14\nclass Sub14 < K14\n  def title14 = 1\nend"], ["undef", "class Base15\n  undef title15\n  def method_missing(*) = 1\nend"],
  ["delegate", "Base16.delegate(:title16, to: :class)"], ["DelegateClass", "class Sub17 < Base17\n  delegate :title17, to: :class\nend"], ["inherited hook", "class Sub18 < Base18\n  %w[title18].each { |n| define_method(n) { 1 } }\nend"], ["ERB file", "class Sub19 < Base19\n  eval(\"def title19 = 1\")\nend"]
].freeze
SHOP = { "write" => { **FORMS.each_index.to_h { |n| ["app/models/base#{n}.rb", "class Base#{n}\n  def title#{n} = \"t\"\n  def label = title#{n}\nend\n"] },
  "app/models/installer.rb" => "class Installer\n  def self.run = require_relative(\"../../tmp/late/all\")\nend\n", "tmp/late/all.rb" => FORMS.map { _1[1] }.join("\n\n") + "\n" } }.freeze
CASES = FORMS.each_with_index.map { |(name, _, value), n| [name, nil, value || "1", "Base#{n}#label"] }.freeze
