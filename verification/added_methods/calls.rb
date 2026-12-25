# What a library adds to Ruby's own classes, asked with values at the edges, beside code that replaces a part of it.
calls = <<~'T'.lines(chomp: true).reject(&:empty?)
  "abc".first
  "".first
  "abc".first(0)
  "abc".first(9)
  "".last
  "abc".last(2)
  "abc".at(9)
  "abc".at(1..9)
  "abc".at(/z/)
  "abc".at("z")
  "abc".from(9)
  "abc".from(1)
  "abc".to(1)
  "".to(-9)
  "abc".html_safe.first
  "abc".html_safe.last(2)
  "abc".html_safe.at(9)
  "abc".html_safe.from(9)
  "abc".html_safe.dup
  "abc".html_safe.titleize
  "abc".html_safe.squish
  "abc".inquiry
  "abc".inquiry.first
  "abc".mb_chars
  "abc".is_utf8?
  "abc".exclude?("a")
  "".to_date
  "x1".to_time
  "".to_time
  "2026-01-01".to_date
  "".to_datetime
  "String".constantize
  "Nope".safe_constantize
  "String".safe_constantize
  "post".foreign_key
  "post".foreign_key(false)
  "post".pluralize
  "post".pluralize(1)
  "post".singularize
  "post".tableize
  "post".classify
  "post".demodulize
  "A::B".deconstantize
  "post one".parameterize
  "post one".truncate(2)
  "post one".truncate(2, omission: "")
  "post one".truncate_words(1)
  "post one".truncate_bytes(3)
  "post one".truncate_bytes(300)
  "post one".remove("one")
  "post one".remove!("zzz")
  "post one".squish!
  " a\n".strip_heredoc
  "a".indent(1)
  "a".dup.indent!(0)
  "".dup.indent!(2)
  "post".upcase_first
  "".upcase_first
  "Post".downcase_first
  "a".in?(["a"])
  "a".presence_in(["b"])
  "a".presence_in(["a"])
  "a".blank?
  "a".to_param
  "a".to_query("b")
  "a".acts_like_string?
  "a".acts_like?(:time)
  "a".try(:zip)
  "a".deep_dup
  "a".duplicable?
  "a".html_safe?
  "a".to_str.dup
  "a".hash
  "a".instance_values
  "a".with_options(a: 1)
  "a".as_json
  "a".to_json
  :a.starts_with?("a")
  :a.to_param
  :a.dup
  1.dup
  nil.dup
  nil.to_param
  nil.to_a.dup
  1.ordinal
  1.ordinalize
  4.multiple_of?(2)
  4.megabytes
  4.5.megabytes
  4.kilobytes
  4.byte
  0.gigabytes
  4.5.bytes
  4.months
  4.years
  4.in_milliseconds
  4.5.in_milliseconds
  4.minutes
  4.5.hours
  4.to_param
  4r.megabytes
  BigDecimal("4").megabytes
  4.to_fs(:delimited)
  4.5.to_fs(:rounded)
  4.to_fs
  4.html_safe?
  [].including(1)
  [1].including([2])
  [1].excluding(1)
  [1].without(1)
  [].second
  [1, 2].second
  [1].third
  [1].third_to_last
  [1].second_to_last
  [1, 2].forty_two
  [1].from(3)
  [1].from(1)
  [1].to(3)
  [1].to(-5)
  [1].extract_options!
  [{ a: 1 }].extract_options!
  [1, 2].extract! { _1 > 1 }
  [1, 2].extract!
  [1, 2].in_groups(2)
  [1, 2].in_groups(2) { 1 }
  [1, 2, 3].in_groups_of(2)
  [1, 2, 3].in_groups_of(2) { 1 }
  [1, 2, 3].split(2)
  [1, 2, 3].split { _1 == 2 }
  [].to_sentence
  [1, 2].to_sentence
  [1].to_fs
  [].to_fs(:db)
  [1].to_param
  [1].to_query("a")
  [1].inquiry
  [1].deep_dup
  [1].many?
  [1].exclude?(1)
  [1].index_by(&:to_s)
  [1].index_by
  [1].index_with(2)
  [1].index_with { 2 }
  [{ a: 1 }].pluck(:a)
  [{ a: 1 }].pluck(:a, :b)
  [{ a: 1 }].pick(:a)
  [].pick(:a)
  [1].sole
  [1, 2].minimum(:to_s)
  [].maximum(:to_s)
  [nil, 1].compact_blank
  [1].in_order_of(:to_i, [1])
  Array.wrap(nil)
  Array.wrap(1)
  Array.wrap([1])
  [1].as_json
  [1].dup
  [1].eql?(1)
  { a: 1 }.except!(:a)
  { a: 1 }.slice!(:a)
  { a: 1 }.extract!(:a)
  { a: 1 }.stringify_keys
  { a: 1 }.stringify_keys!
  { a: 1 }.symbolize_keys
  { a: 1 }.deep_symbolize_keys
  { a: 1 }.to_options
  { a: 1 }.assert_valid_keys(:a)
  { a: 1 }.deep_merge(b: 1)
  { a: 1 }.deep_merge?(1)
  { a: 1 }.reverse_merge(b: 1)
  { a: 1 }.with_defaults(b: 1)
  { a: 1 }.reverse_update(b: 1)
  { a: 1 }.with_indifferent_access
  { a: 1 }.nested_under_indifferent_access
  { a: 1 }.with_indifferent_access.dup
  { a: 1 }.with_indifferent_access.except(:a)
  { a: 1 }.with_indifferent_access.deep_dup
  { a: 1 }.with_indifferent_access.symbolize_keys
  { a: 1 }.with_indifferent_access.to_hash
  { a: 1 }.deep_dup
  { a: nil }.compact_blank
  { a: nil }.compact_blank!
  { a: 1 }.extractable_options?
  { a: 1 }.to_query
  { a: 1 }.to_param
  { a: 1 }.to_xml
  { a: 1 }.deep_transform_values(&:to_s)
  { a: 1 }.deep_transform_keys(&:to_s)
  (1..2).overlap?(3..4)
  (1..2).to_fs
  (1..2).to_fs(:db)
  (1..2).sum
  (1..2).as_json
  Set[1].dup
  Set[1].eql?(1)
  Set[1].hash
  Set[1].as_json
  Pathname.new("x").existence
  Pathname.new("/").existence
  Pathname.new("x").as_json
  Pathname.new("x").dup
  Date.new(2026, 1, 1).tomorrow
  Date.new(2026, 1, 1).ago(1)
  Date.new(2026, 1, 1).since(1)
  Date.new(2026, 1, 1).beginning_of_day
  Date.new(2026, 1, 1).end_of_month
  Date.new(2026, 1, 1).all_month
  Date.new(2026, 1, 1).all_day
  Date.new(2026, 1, 1).next_weekday
  Date.new(2026, 1, 1).to_fs(:db)
  Date.new(2026, 1, 1).to_fs(:nope)
  Date.new(2026, 1, 1).readable_inspect
  Date.new(2026, 1, 1).change(year: 1)
  Date.new(2026, 1, 1).advance(days: 1)
  Date.new(2026, 1, 1).on_weekend?
  Date.new(2026, 1, 1).today?
  Date.new(2026, 1, 1).in_time_zone
  Date.new(2026, 1, 1).midnight
  Date.new(2026, 1, 1).days_to_week_start
  Date.current
  Date.yesterday
  Date.beginning_of_week
  Date.find_beginning_of_week!(:monday)
  Time.at(0).beginning_of_day
  Time.at(0).to_fs
  Time.at(0).sec_fraction
  Time.at(0).seconds_since_midnight
  Time.at(0).seconds_until_end_of_day
  Time.at(0).in_time_zone
  Time.at(0).ago(1)
  Time.at(0).since(1)
  Time.at(0).change(min: 0)
  Time.at(0).change(offset: "+01:00")
  Time.at(0).advance(months: 1)
  Time.at(0).formatted_offset
  Time.at(0).utc.formatted_offset(true, "Z")
  Time.at(0).all_day
  Time.at(0).prev_day
  Time.at(0).next_occurring(:monday)
  Time.at(0).to_param
  Time.at(0).as_json
  Time.at(0).past?
  Time.days_in_month(1)
  Time.days_in_year
  Time.find_zone("nope")
  Time.find_zone("UTC")
  Time.find_zone!("UTC")
  Time.zone_default
  Time.current
  Time.rfc3339("2026-01-01T00:00:00Z")
  DateTime.new(2026, 1, 1).to_fs
  DateTime.new(2026, 1, 1).utc
  DateTime.new(2026, 1, 1).to_i
  DateTime.new(2026, 1, 1).to_f
  DateTime.new(2026, 1, 1).subsec
  DateTime.new(2026, 1, 1).nsec
  DateTime.new(2026, 1, 1).seconds_since_midnight
  BigDecimal("1").to_fs
  BigDecimal("1").as_json
  BigDecimal("1").duplicable?
  1.0.as_json
  (0.0 / 0).as_json
  true.to_param
  true.dup
  method(:puts).duplicable?
  String.superclass_delegating_accessor(:z) rescue 1
  String.module_parent
  String.module_parent_name
  ActiveSupport::Inflector.module_parent_name
  String.module_parents
  String.descendants.first(0)
  String.subclasses.first(0)
  Class.new.anonymous?
  Object.new.instance_variable_names
  Object.new.presence
  Object.new.to_param
  File.atomic_write("/tmp/zq") { 1 }
  Digest::UUID.uuid_v4
  SecureRandom.base58
  SecureRandom.base36(3)
  Benchmark.ms { 1 }
  Random.new(1).dup
  /a/.dup
  /a/.multiline?
  /a/.eql?(1)
  RuntimeError.new("a").as_json
  URI("http://a").as_json
  $stdout.as_json
  LoadError.new("a").is_missing?("a")
  NameError.new("a").missing_name
  NameError.new("a").missing_name?("a")
  Thread.current.dup rescue 1
  Struct.new(:a).new(1).as_json
  [3, 1].to_set.exclude?(1)
  [1.5, 2].sum
  ["a"].sum("")
  [[1]].sum([])
  ENV.as_json.class
T
groups = calls.each_slice(68).with_index.map do |some, i|
  names = some.each_with_index.map { |one, n| "  def z_#{i}_#{n} = #{one}\n" }
  ["added #{i}", { "app/models/zuse.rb" => "class Zuse\n#{names.join}end\n" }, "Zuse"]
end
late = "  def initialize = Zlate.new.go\n"
few = "  def z_first = \"abc\".first\n  def z_last = \"abc\".last(2)\n  def z_at = \"abc\".at(1)\n  def z_plus = [1].including(2)\n  def z_mega = 4.megabytes\n  def z_float = 4.5.megabytes\n  def z_dup = \"a\".dup\n  def z_set = Set[1].eql?(1)\n  def z_ord = 4.ordinalize\n  def z_path = Pathname.new(\"/\").existence\n  def z_low = Zstr.new(\"abc\").first\n  def z_mix = [\"a\", Zstr.new(\"abc\")].last.first\n  def z_way = (rand > 2 ? \"a\" : Zstr.new(\"abc\")).first\n  def z_sum = [1, 2].in_groups_of(2)\n"
zstr = "class Zstr < String\nend\n"
other = ->(name, before, more = {}) { ["beside: #{name}", { "app/models/zstr.rb" => zstr, "app/models/zuse.rb" => "class Zuse\n#{before}#{few}end\n" }.merge(more), "Zuse"] }
go = ->(text) { { "app/models/zlate.rb" => "class Zlate\n  def go\n    #{text}\n  end\nend\nmodule Zfive\n  def first(*) = 5\n  def [](*) = 5\n  def flatten(*) = [5]\n  def +(_) = 5\n  def *(_) = \"5\"\n  def dup = 5\n  def eql?(_) = 5\n  def existence = 5\n  def ordinalize = 5\nend\n" } }
[*groups,
 other.("right", ""),
 other.("a class below writes it over", "", { "app/models/zstr.rb" => "class Zstr < String\n  def first(*) = 5\nend\n" }),
 other.("a class below writes what its body calls", "", { "app/models/zstr.rb" => "class Zstr < String\n  def [](*) = 5\n  def to(*) = 5\nend\n" }),
 other.("a class below, dup", "", { "app/models/zstr.rb" => "class Zstr < String\n  def dup = 5\n  def first(*) = dup\nend\n" }),
 other.("String takes a module late", late, go.("String.prepend(Zfive)")),
 other.("Integer takes a module late", late, go.("Integer.prepend(Zfive)")),
 other.("Numeric takes a module late", late, go.("Numeric.prepend(Zfive)")),
 other.("Array takes a module late", late, go.("Array.prepend(Zfive)")),
 other.("Set takes a module late", late, go.("Set.prepend(Zfive)")),
 other.("one object late", "", { "app/models/zuse.rb" => "class Zuse\n  def z_one\n    s = +\"abc\"\n    s.extend(Zfive)\n    s.first\n  end\n  def z_two\n    s = +\"abc\"\n    s.define_singleton_method(:[]) { |*| 5 }\n    s.first\n  end\n  def z_first = \"abc\".first\nend\n" }.merge(go.("1"))),
 other.("a constant of the numbers", "", { "config/initializers/zz.rb" => "Numeric.send(:remove_const, :MEGABYTE)\nNumeric::MEGABYTE = 1.5\n" }),
 other.("the app's own at the boot", "", { "config/initializers/zz.rb" => "class Numeric\n  def megabytes = \"m\"\nend\nclass String\n  def first(*) = 5\nend\n" }),
 other.("the app's own, below Numeric", "", { "config/initializers/zz.rb" => "class Integer\n  def megabytes = \"m\"\nend\n" }),
 other.("the app's own, in Comparable", "", { "config/initializers/zz.rb" => "module Comparable\n  def megabytes = \"m\"\n  def ordinalize = 5\nend\n" })]
