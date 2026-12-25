# More calls on what a library adds, on objects of a class below the one that the type names.
calls = <<~'T'.lines(chomp: true).reject(&:empty?)
  "abc".html_safe.squish.html_safe?
  "abc".html_safe.first.html_safe?
  "abc".html_safe.first.dup
  "abc".html_safe.squish.duplicable?
  "abc".html_safe.squish.to_str.html_safe?
  "abc".inquiry.first.html_safe?
  [1].inquiry.dup
  [1].inquiry.including(2)
  [1].inquiry.from(0)
  [1].inquiry.excluding(2)
  File.atomic_write("/tmp/zq") { "s" }
  File.atomic_write("/tmp/zq") { nil }
  File.atomic_write("/tmp/zq") { |f| f.write("s") }
  (1..2).sum { 1.5 }
  (1..2).sum(0.5)
  (1.5..2).sum rescue 1
  [1, 2].sum { 1.5 }
  [nil].sum { 1 }
  "2026-01-01".to_time(:utc)
  "2026-01-01 10:00".to_time(:local)
  Time.at(0).advance(seconds: 1.5)
  Time.current.beginning_of_day
  Time.current.to_time.all_day
  DateTime.now.tomorrow
  DateTime.now.end_of_month
  DateTime.now.all_month
  DateTime.now.change(hour: 1)
  DateTime.now.in_time_zone
  DateTime.now.readable_inspect
  DateTime.current
  DateTime.now.ago(1)
  DateTime.now.midnight
  Date.today.advance(days: 1)
  Date.today.in_time_zone("Tokyo")
  Date.find_beginning_of_week!("monday") rescue 1
  Date.beginning_of_week
  { a: 1 }.with_indifferent_access.symbolize_keys.with_indifferent_access.stringify_keys
  { a: 1 }.with_indifferent_access.slice!(:a)
  { a: 1 }.with_indifferent_access.reverse_merge(b: 1)
  { a: 1 }.with_indifferent_access.compact_blank
  { a: 1 }.with_indifferent_access.deep_transform_keys(&:to_s)
  { a: 1 }.with_indifferent_access.assert_valid_keys("a")
  { a: { b: 1 } }.deep_merge({ a: 1 }) { 2 }
  4.megabytes.kilobytes
  4.bytes.megabytes
  4.byte.byte
  4.5.to_param
  4.5.multiple_of?(2) rescue 1
  4.5.exabytes
  (2**70).megabytes
  -4.megabytes
  4.days
  4.fortnights
  4.html_safe?
  4.duplicable?
  4.5.duplicable?
  4.to_query("a")
  4.0.as_json
  (1.0 / 0).as_json
  4.as_json
  "a".as_json(only: 1)
  { a: :b }.as_json
  { a: :b }.as_json(only: :a)
  [:a].as_json
  [1, nil].to_sentence
  [1].to_sentence(locale: nil)
  "post".pluralize(2, :en)
  "post".pluralize("1")
  "a-b".underscore
  "a_b".camelize(:lower)
  "a_b".humanize
  "a_b".dasherize
  "é".parameterize(preserve_case: true)
  "a".truncate_words(1)
  "abc".at(-9)
  "abc".to(-9)
  "abc".to(9)
  "abc".from(-9)
  "a b".remove(/a/, "b")
  "a".indent(2, nil, true)
  "a".dup.indent!(1)
  "a".presence_in("abc")
  1.presence_in([1])
  1.in?([1])
  1.presence
  "".presence
  " ".html_safe.presence
  nil.presence
  false.presence
  nil.try(:x)
  "a".try(:size)
  "a".try { 1 }
  "a".acts_like?("string")
  Pathname.new("x").existence&.dup
  Pathname.new("/").existence&.existence
  Object.new.with_options(a: 1) { 1 }
  Object.new.with_options(a: 1)
  Object.new.with { 1 }
  Struct.new(:a).new(1).with(a: 2) { "s" }
  "a".with_indifferent_access rescue 1
  Array.wrap("a")
  Array.wrap({ a: 1 })
  Array.wrap(nil).including(1)
  Hash.from_xml("<a>1</a>")
  Time.zone.now.to_date.tomorrow
  Time.at(0) <=> 1
  Time.at(0) - Time.at(1)
  Time.at(0).compare_with_coercion(1)
  Time.at(0).eql_with_coercion(1)
  Date.today.compare_with_coercion(1)
  Date.today <=> Time.now
  Date.today.plus_with_duration(1.day)
  Date.today.minus_with_duration(1.day)
  Date.today.minus_with_duration(Date.today)
  Time.at(0).plus_with_duration(1.day)
  Time.at(0).minus_with_duration(1.day)
  Time.at(0).minus_with_coercion(Time.at(1))
  Time.at(0).minus_with_duration(Time.at(1))
  Time.at(0).minus_without_duration(Time.at(1))
  Time.at(0).minus_without_duration(1)
  Time.at(0).to_default_s
  Time.at_with_coercion(1)
  Time.at_without_coercion(1)
  [1].to_default_s
  (1..2).each_entry.to_a.many?
  Module.new.module_parent_name
  Zuse.module_parent_name
  Zuse.module_parent
  Zuse.delegate(:z, to: :y)
  Zuse.mattr_accessor(:zq)
  Zuse.cattr_reader(:zw)
  Zuse.class_attribute(:zr)
  Zuse.redefine_method(:zz) { 1 }
  Zuse.silence_redefinition_of_method(:zz)
  Zuse.remove_possible_method(:zz)
  Zuse.alias_attribute(:za, :zb)
  Zuse.instance_method(:z_0_0).dup
  Zuse.attr_internal(:zi)
  Zuse.dup
  Zuse.new.dup
  Zuse.new.html_safe?
  Zuse.new.duplicable?
  Zuse.new.acts_like?(:a)
T
groups = calls.each_slice(70).with_index.map do |some, i|
  names = some.each_with_index.map { |one, n| "  def z_#{i}_#{n} = #{one}\n" }
  ["more #{i}", { "app/models/zuse.rb" => "class Zuse\n#{names.join}end\n" }, "Zuse"]
end
