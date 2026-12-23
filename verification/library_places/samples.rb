# frozen_string_literal: true

# The receivers, the arguments, and the values under test of conformance.rb.
# It holds no claim: a claim that a value outside this file breaks is wrong.

require "bigdecimal"
require "date"
require "delegate"
require "ipaddr"
require "pathname"
require "set"
require "stringio"
require "uri"

module Samples
  # Each class or module whose methods are tried, with whether they are its
  # own (File.basename) or those of its objects. Ruby's core alone: the
  # code of a library that comes as a gem is the one the app's lock names,
  # and a contract that read its bodies says what it asks.
  OWNERS = [
    *%w[String Symbol Integer Float Rational Array Hash Range Set Regexp MatchData Time File NilClass TrueClass].map { [_1, false] },
    *%w[String Integer Float Array Hash Set Regexp Time File Dir Random Math Encoding Kernel].map { [_1, true] }
  ].freeze

  # Methods that would end the process, change the machine, wait, or ask
  # the object itself for its own insides.
  UNSAFE = %i[
    abort exit exit! fork exec spawn system trap daemon kill sleep select syscall wait wait2 waitall waitpid waitpid2 detach warmup setproctitle clock_settime
    unlink rename link symlink truncate chmod lchmod chown lchown utime lutime mkfifo umask mkdir rmdir chdir chroot fchdir rmtree
    copy_stream mktmpdir make_link make_symlink popen pipe sysopen open for_fd reopen setegid seteuid setgid setuid setgroups initgroups setpgid setpriority setrlimit setsid maxgroups= egid= euid= gid= uid= groups= setpgrp setresgid setresuid setreuid setregid
    instance_eval instance_exec class_eval class_exec module_eval module_exec send __send__ public_send method public_method singleton_method define_singleton_method define_method
    instance_variable_get instance_variable_set remove_instance_variable instance_variable_defined? extend const_get const_set const_source_location const_missing const_defined? remove_const autoload autoload? include prepend
    remove_method undef_method alias_method attr attr_reader attr_writer attr_accessor private public protected private_constant public_constant deprecate_constant private_class_method public_class_method module_function refine using instance_method public_instance_method
    remove_class_variable class_variable_get class_variable_set class_variable_defined? method_defined? public_method_defined? private_method_defined? protected_method_defined? set_temporary_name
    enum_for to_enum then yield_self tap display default_external= default_internal= load_file unsafe_load_file safe_load_file cycle
    kernel_open getaddrinfo seed= srand
  ].to_set.freeze

  # The functions of Kernel that only make a value of what they are handed,
  # or print it. The checker names them as methods of an object.
  KERNEL = %i[Array Complex Float Hash Integer Rational String format p print puts rand sprintf].freeze

  # A row holds for the class that writes the method. One of Object, Module,
  # Enumerable, or Comparable runs on classes that no sample shows. File
  # takes most of its own from IO.
  def self.tried?(owner, singleton, method, at)
    return singleton && KERNEL.include?(method) if owner == "Kernel"
    return false if method == :delete && singleton

    !UNSAFE.include?(method) && (at == "::#{owner}" || (owner == "File" && at == "::IO"))
  end

  # The receivers of an owner, made again for every call, since a call may
  # change one. Empty, full, and frozen ones each show another way.
  def self.receivers(owner, singleton)
    return [-> { Object.const_get(owner) }] if singleton

    {
      "String" => [-> { +"" }, -> { +"a,b c1" }, -> { +"%s" }, -> { "abc" }, -> { [255, 0].pack("C*") }, -> { +"12" }],
      "Symbol" => [-> { :"" }, -> { :abc }], "Integer" => [-> { 0 }, -> { 3 }, -> { -7 }, -> { 2**70 }],
      "Float" => [-> { 0.0 }, -> { 1.5 }, -> { Float::NAN }, -> { Float::INFINITY }], "Rational" => [-> { 0r }, -> { 3/2r }],
      "Array" => [-> { [] }, -> { [1, "a", nil] }, -> { [[1, 2], ["a", :b]] }, -> { ["b", "a"] }, -> { [1, 2, 3].freeze }, -> { [[]] }],
      "Hash" => [-> { {} }, -> { { a: 1, "b" => [2] } }, -> { { 1 => { 2 => 3 } } }, -> { Hash.new(5) }, -> { { a: 1 }.freeze }, -> { { a: 1 }.compare_by_identity }],
      "Range" => [-> { (1..3) }, -> { ("a".."c") }, -> { (1..) }, -> { (..3) }, -> { (3..1) }, -> { (nil..nil) }, -> { (1.0..2.0) }],
      "Set" => [-> { Set.new }, -> { Set[1, "a"] }, -> { Set[1].freeze }], "Regexp" => [-> { // }, -> { /a(?<x>.)?/ }],
      "MatchData" => [-> { /a(?<x>.)?/.match("ab") }, -> { /(a)?/.match("") }], "Time" => [-> { Time.at(0) }, -> { Time.new(2026, 1, 2, 3, 4, 5, "+09:00") }],
      "File" => [-> { File.open("sample", "w+") }, -> { File.open("sample", "w+").tap { |file| file << "ab\ncd\n"; file.rewind } }],
      "NilClass" => [-> { nil }], "TrueClass" => [-> { true }]
    }.fetch(owner)
  end

  # An object of a class of its own that answers one conversion beside what
  # every object answers.
  def self.answering(name, value) = Class.new { define_method(name) { |*| value } }.new

  # An object that answers one name by method_missing, as a proxy does.
  def self.missing(name, value)
    Class.new do
      define_method(:respond_to_missing?) { |asked, _ = false| asked == name }
      define_method(:method_missing) { |asked, *rest| asked == name ? value : super(asked, *rest) }
    end.new
  end

  # A quantity that is no Numeric and hands every name on to its number, as
  # ActiveSupport::Duration does.
  class Quantity < SimpleDelegator
    def coerce(other) = [other, __getobj__]
  end

  # What Time asks of a zone, as ActiveSupport::TimeZone answers it.
  class Zone
    def utc_to_local(time) = time + 32_400
    def local_to_utc(time) = time - 32_400
  end

  # A number of a class of its own.
  class Amount < Numeric
    def coerce(other) = [other.to_f, 2.0]
    def to_int = 1
  end

  # Texts that some method reads in a way of its own: a month, an offset, a
  # zone, an encoding, a mode, a place to seek from.
  TEXTS = ["1", "1.5", "0x1", "jan", "+09:00", "UTC", "Z", "r", "w", "SET", "a-c", ".", "sample", "C", "m", "\n", "root", "utf-8:utf-8", "2026-01-02 03:04:05"].freeze

  VALUES = {
    **TEXTS.flat_map { |text| [["text #{text.inspect}", -> { +text }], ["to_str #{text.inspect}", -> { answering(:to_str, +text) }]] }.to_h,
    **%i[SET CUR END DATA HOLE begin utf_8 r].to_h { |word| [word.inspect, -> { word }] },
    **[0, -1, 2, 5].flat_map { |number| [["to_int #{number}", -> { answering(:to_int, number) }], ["to_r #{number}", -> { answering(:to_r, number.to_r) }], ["to_f #{number}", -> { answering(:to_f, number.to_f) }], ["quantity #{number}", -> { Quantity.new(number) }]] }.to_h,
    **[2, 3, 8, 16, 100, -100, 0.0, -0.5, 1.9, Float::INFINITY, 1/2r].to_h { |number| [number.inspect, -> { number }] },
    **[[:to_str, "a"], [:to_int, 1], [:to_path, "/tmp"], [:to_ary, [1]], [:coerce, [7, 2]]].to_h { |name, value| ["proxy #{name}", -> { missing(name, value) }] },
    **[[7, 2], [1r, 2r], [0, 5]].to_h { |pair| ["coerce #{pair}", -> { answering(:coerce, pair) }] },
    **["sample", "a"].to_h { |path| ["to_path #{path}", -> { answering(:to_path, path) }] },
    **[0..1, 1.., ..1, 0.0..1.0, 5..1].to_h { |range| ["range #{range.inspect}", -> { range }] },
    **{ "like a range" => [0, 1], "like a range of floats" => [0.0, 1.0], "like an endless range" => [0, nil] }.transform_values { |from, to| -> { Class.new { define_method(:begin) { from }; define_method(:end) { to }; define_method(:exclude_end?) { false } }.new } },
    "steps" => -> { (0..3) % 2 }, "quantity 0.5" => -> { Quantity.new(0.5) }, "amount" => -> { Amount.new }, "zone" => -> { Zone.new }, "DateTime" => -> { DateTime.new(2026, 1, 2) },
    "coerce and *" => -> { Class.new { define_method(:coerce) { |_| [7r, 2r] }; define_method(:*) { |_| 2r } }.new },
    "divmod" => -> { answering(:divmod, [1, 0]) }, "abs" => -> { answering(:abs, 1/2r) }, "-@" => -> { answering(:-@, 1) }, "=~" => -> { answering(:=~, 0) }, "to_ary []" => -> { answering(:to_ary, []) }, "to_hash {}" => -> { answering(:to_hash, {}) },
    "Array below" => -> { Class.new(Array)[1] }, "String below" => -> { Class.new(String).new("a") }, "Hash below" => -> { Class.new(Hash).new }, "[/a/]" => -> { [/a/] }, "[nil]" => -> { [nil] }, "[['a',1]]" => -> { [["a", 1]] }, "lazy" => -> { [1].lazy }, "Dir" => -> { Dir.new(".") }, "Stat" => -> { File.stat(".") },
    "object" => -> { Object.new }, "nil" => -> { nil }, "true" => -> { true }, "false" => -> { false },
    "0" => -> { 0 }, "1" => -> { 1 }, "-1" => -> { -1 }, "2**70" => -> { 2**70 }, "1.5" => -> { 1.5 }, "NaN" => -> { Float::NAN }, "2r" => -> { 2r }, "1i" => -> { 1i }, "BigDecimal" => -> { BigDecimal("1.5") },
    "''" => -> { +"" }, "'a'" => -> { +"a" }, "'12'" => -> { +"12" }, "date text" => -> { +"2026-01-02 03:04:05" }, "path" => -> { +"/tmp" }, "address" => -> { +"10.0.0.1" }, "json" => -> { +'{"a":1}' }, "url" => -> { +"http://a.example/b" }, "binary" => -> { [255].pack("C") }, "encoding name" => -> { +"UTF-8" }, "%s" => -> { +"%s" },
    ":a" => -> { :a }, ":''" => -> { :"" }, "[]" => -> { [] }, "[1]" => -> { [1] }, "['a']" => -> { ["a"] }, "[[1,2]]" => -> { [[1, 2]] }, "{}" => -> { {} }, "{a: 1}" => -> { { a: 1 } }, "Set" => -> { Set[1] },
    "1..2" => -> { 1..2 }, "'a'..'b'" => -> { "a".."b" }, "nil..nil" => -> { nil..nil }, "//" => -> { /a/ }, "proc" => -> { proc { |*| 1 } }, "method" => -> { 1.method(:+) }, "String" => -> { String }, "Comparable" => -> { Comparable },
    "Time" => -> { Time.at(0) }, "Date" => -> { Date.new(2026, 1, 2) }, "Pathname" => -> { Pathname("/tmp") }, "StringIO" => -> { StringIO.new(+"{}") }, "File" => -> { File.open("/dev/null") }, "Encoding" => -> { Encoding::UTF_8 }, "URI" => -> { URI("http://a.example/b") }, "Random" => -> { Random.new(1) }, "IPAddr" => -> { IPAddr.new("10.0.0.1") }, "enumerator" => -> { [1, 2].each }, "Struct" => -> { Struct.new(:a).new(1) }, "error" => -> { RuntimeError.new("x") }, "MatchData" => -> { /a/.match("a") },
    **{ to_str: "a", to_s: "a", to_int: 1, to_i: 1, to_f: 1.5, to_r: 1r, to_sym: :a, to_path: "/tmp", to_ary: [1, 2], to_a: [1, 2], to_hash: { a: 1 }, to_h: { a: 1 }, to_proc: proc { |*| 1 }, to_regexp: /a/, to_io: $stdin, to_json: "1", to_time: Time.at(0), to_set: Set[1],
        read: "{}", each: nil, each_entry: nil, begin: 1, call: 1, "<=>": 0, coerce: [1, 1], bytesize: 1, "===": true, "==": true, succ: 1, size: 1, length: 1, keys: [] }.to_h { |name, value| ["only #{name}", -> { answering(name, value) }] }
  }.freeze

  # What the other places of a call hold, by the parts of their types.
  FILL = { "::String" => ["a", "", "UTF-8"], "to_str" => ["a", "", "UTF-8"], "::Integer" => [0, 1, 3], "to_int" => [0, 1, 3], "::Float" => [1.5], "::Symbol" => [:a], "::Regexp" => [/a/], "::Array" => [[], [1, 2]], "to_ary" => [[], [1, 2]], "::Hash" => [{}, { a: 1 }], "to_hash" => [{}, { a: 1 }], "::Range" => [0..1] }.freeze

  def self.filler(parts)
    return [1, "a", nil] if parts.nil?

    parts.flat_map do |part|
      { "true" => [true], "false" => [false], "nil" => [nil] }[part["type"]] || FILL[part["class"] || part["answers"]&.first] || []
    end.uniq.first(5)
  end
end
