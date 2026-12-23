# frozen_string_literal: true

# The receivers, the arguments, and the values under test of conformance.rb.
# It holds no claim: a claim that a value outside this file breaks is wrong.

require "bigdecimal"
require "date"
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

  VALUES = {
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
