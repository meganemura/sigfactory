# frozen_string_literal: true

# Definitions of a name that a class of Ruby's own answers on itself, as
# `File.extname` does, in a booted app. An instance method of another class
# or module leaves the call as it is. What a text puts on the object itself
# answers in its place, and so does what a subclass has. In the form of
# bin/probe. `RUN=1 ruby object_shop_cases.rb` runs each with Ruby alone and
# prints what the call gives before and after.
ODD = ->(name) { "def #{name}(*) = :odd" }
# name => [the method, the call, how the text changes it, what runs it, other files by path]
OBJECT_FORMS = {
  "control class" => ["extname", "File.extname(\"a.rb\")", "class LateTill\n  NAME\nend\n", nil],
  "control module" => ["basename", "File.basename(\"a.rb\")", "module LateLoud\n  NAME\nend\nclass LateShelf\n  prepend LateLoud\nend\n", nil],
  "control kernel" => ["pwd", "Dir.pwd", "module Kernel\n  NAME\nend\n", nil],
  "control initializer" => ["split", "File.split(\"a/b\")", "", nil,
                            { "config/initializers/late_desk.rb" => "module LateSplit\n  def split(*) = :odd\nend\nRational.prepend(LateSplit)\n" }],
  "control library" => ["cache", "Rails.root", "", nil,
                        { "config/initializers/late_rack.rb" => "module LateRoot\n  def root(*) = :odd\nend\nRational.prepend(LateRoot)\n" }],
  "control elements" => ["shout", "[LateTin.new].map(&:shout)", "class LateTin\n  def shout = 1\nend\n", nil,
                         { "config/initializers/late_can.rb" => "module LateShout\n  def shout(*) = :odd\nend\nRails.application.config.to_prepare { Report.prepend(LateShout) }\n" }],
  "elements" => ["whisper", "[LateCup.new].map(&:whisper)", "module LateWhisper\n  NAME\nend\nclass LateCup\n  def whisper = 1\nend\n", "LateCup.prepend(LateWhisper)"],
  "elements of a class below" => ["murmur", "[LateMug.new, LateBig.new].map(&:murmur)", "class LateMug\n  def murmur = 1\nend\nclass LateBig < LateMug\n  NAME\nend\n", nil],
  "one element" => ["mutter", "ALL_JUGS.map(&:mutter)", "class LateJug\n  def mutter = 1\nend\nALL_JUGS = [LateJug.new].freeze\n", "jug = ALL_JUGS.first\n    def jug.mutter = :odd"],
  "a name of Ruby's on the elements" => ["bytesize", "[LateWord.new(\"a\")].map(&:bytesize)", "class LateWord < String\nend\nclass String\n  NAME\nend\n", nil],
  "extend" => ["dirname", "File.dirname(\"a/b\")", "module LateExtend\n  NAME\nend\n", "File.extend(LateExtend)"],
  "prepend" => ["join", "File.join(\"a\", \"b\")", "module LatePrepend\n  NAME\nend\n", "File.singleton_class.prepend(LatePrepend)"],
  "prepend sent" => ["expand_path", "File.expand_path(\"a\")", "module LateSent\n  NAME\nend\n", "File.singleton_class.send(:prepend, LateSent)"],
  "prepend in a block" => ["absolute_path", "File.absolute_path(\"a\")", "module LateBlock\n  NAME\nend\n", "File.singleton_class.class_eval { prepend LateBlock }"],
  "prepend by its feature" => ["path", "File.path(\"a\")", "module LateFeature\n  NAME\nend\n", "LateFeature.send(:prepend_features, File.singleton_class)"],
  "a module of a module" => ["readlines", "File.readlines(\"/dev/null\")", "module LateInner\n  NAME\nend\nmodule LateOuter\n  include LateInner\nend\n", "File.singleton_class.prepend(LateOuter)"],
  "a method given later" => ["ftype", "File.ftype(\"/\")", "module LateEmpty\nend\n", "LateEmpty.define_method(:ftype) { |*| :odd }\n    File.singleton_class.prepend(LateEmpty)"],
  "a class above" => ["read", "File.read(\"/dev/null\")", "module LateAbove\n  NAME\nend\n", "IO.singleton_class.prepend(LateAbove)"],
  "define_singleton_method" => ["home", "Dir.home", "", "Dir.define_singleton_method(:home) { |*| :odd }"],
  "a singleton def" => ["sqrt", "Integer.sqrt(4)", "", "one = Integer\n    def one.sqrt(*) = :odd"],
  "instance_eval" => ["escape", "Regexp.escape(\"a\")", "", "Regexp.instance_eval { def escape(*) = :odd }"],
  "an alias" => ["clock_getres", "Process.clock_getres(Process::CLOCK_REALTIME)", "module Process\n  def self.odd(*) = :odd\nend\n", "Process.singleton_class.alias_method(:clock_getres, :odd)"],
  "a file that no boot runs" => ["clock_gettime", "Process.clock_gettime(Process::CLOCK_REALTIME)", "module LateFile\n  NAME\nend\n", "load \"./lib/patches/late_process.rb\"",
                               { "lib/patches/late_process.rb" => "class << Process\n  prepend LateFile\nend\n" }],
  "a subclass" => ["binread", "LateReader.binread(\"/dev/null\")", "module LateRead\n  NAME\nend\nclass LateReader < File\n  extend LateRead\nend\n", nil],
  "a subclass in a constant" => ["birthtime", "LATE_BORN.mtime(\"/\")", "module LateBorn\n  def mtime(*) = :odd\nend\nLATE_BORN = Class.new(File) { extend LateBorn }\n", nil],
  "a class in a local" => ["atime", "(rand > 2 ? File : LateSeen).atime(\"/\")", "module LateAt\n  NAME\nend\nclass LateSeen < File\n  extend LateAt\nend\n", nil],
  "a constant of the same name" => ["ctime", "LateHold::File.ctime(\"/\")", "module LateHold\n  module LateCt\n    NAME\n  end\n  File = Class.new(::File) { extend LateCt }\nend\n", nil]
}.freeze
ONLY = ENV["ONLY"] && Regexp.new(ENV["ONLY"])
KEPT = OBJECT_FORMS.each_with_index.filter_map { |(name, form), at| [name, "Late#{("A".."ZZ").to_a[at]}Note", form] if ONLY.nil? || name.match?(ONLY) }
FILES = KEPT.to_h do |_, note, (method, call, change, run)|
  ["app/models/#{note.gsub(/(?<!^)([A-Z])/, '_\1').downcase}.rb", "class #{note}\n  def go\n    #{run || 'nil'}\n  end\n\n  def said = #{call}\nend\n#{change.gsub('NAME', ODD.(method))}"]
end
PATCHES = KEPT.map { |_, _, form| form[4] || {} }.reduce({}, :merge).freeze
SHOP = { "write" => FILES.merge(PATCHES) }.freeze
if ENV["RUN"]
  require "pathname"
  require "fileutils"
  Rails = Struct.new(:root).new(Pathname("/tmp/late_objects"))
  PATCHES.each do |path, text|
    FileUtils.mkdir_p(File.dirname("/tmp/late_objects/#{path}"))
    File.write("/tmp/late_objects/#{path}", text)
  end
  texts = FILES.values
  KEPT.each_with_index do |(name, note), at|
    out = IO.popen(["ruby", "-W0", "-rpathname", "-e", "Rails = Struct.new(:root).new(Pathname(\"/tmp/late_objects\"))\n#{texts[at]}\nn = #{note}.new\na = n.said\nn.go\nb = n.said\n$stdout.write([a, b].inspect)"], err: %i[child out], &:read)
    puts "#{name}: #{out}"
  end
end
ANSWERS = Hash.new(":odd").merge("control class" => "\".rb\"", "control module" => "\"a.rb\"", "control kernel" => "\"/\"", "control initializer" => "[\"a\", \"b\"]", "control library" => "Pathname(\"/\")", "control elements" => "[1]", "elements" => "[:odd]", "elements of a class below" => "[1, :odd]", "one element" => "[:odd]", "a name of Ruby's on the elements" => "[:odd]", "extend" => "\"a\"").freeze
CASES = KEPT.map { |name, note, _| [name, nil, ANSWERS[name], "#{note}#said"] }.freeze
