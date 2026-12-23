# frozen_string_literal: true

# Programs at random that put modules into classes they do not name, and Ruby
# as the judge. Each program is one text with two classes and up to four
# modules. It is loaded in a process of its own, and each def of the classes
# is asked whether a call still reaches it. A def that a call does not reach,
# and that Redefined.places does not name, is a MISS. The program is then cut
# down to the lines that the miss needs.
#
#   SIGFACTORY=<checkout> bundle exec ruby runs.rb COUNT SEED
#
# KNOWN=a,b leaves the named items out of the programs (ITEMS, MIXERS).
require "bundler/setup"
require "active_support/all"
require "tmpdir"
$LOAD_PATH.unshift("#{ENV.fetch("SIGFACTORY")}/lib")
require "sigfactory"
%w[outline closed_world given_names redefined].each { require "sigfactory/#{_1}" }

NAMES = %w[x y z].freeze
MODS = %w[M N K].freeze
KNOWN = ENV.fetch("KNOWN", "").split(",").map(&:to_sym)

# What stands for a library: code the texts do not show. The receiver of a
# mixin comes from it.
module Lib
  def x = :lib
end
module Outside
  def self.pick(number)
    [-> { Box }, -> { Box }, -> { Base }, -> { M }, -> { N }, -> { K }, -> { Box.singleton_class }, -> { M::ClassMethods }, -> { M.singleton_class }, -> { Base.singleton_class }].fetch(number).call
  end
end

R = Random.new(ARGV.fetch(1).to_i)
pick = ->(list) { list[R.rand(list.size)] }
name = -> { pick.(NAMES) }
mod = -> { pick.(MODS) }
# RECEIVERS=0,1,3 leaves out the others of Outside.pick, such as a singleton
# class (6, 8, 9).
receivers = ENV.fetch("RECEIVERS", (0..9).to_a.join(",")).split(",")
number = -> { pick.(receivers) }
const = -> { R.rand(4).zero? ? "::#{mod.()}" : mod.() }

# The items of a module's body. An item may hold others.
ITEMS = {
  def: -> { "def #{name.()} = 2" }, define: -> { "define_method(:#{name.()}) { 2 }" }, reader: -> { "attr_reader :#{name.()}" }, aliased: -> { "def w = 2\nalias_method :#{name.()}, :w" }, alias: -> { "def w = 2\nalias #{name.()} w" },
  delegated: -> { "delegate :#{name.()}, to: :class" }, private: -> { "private def #{name.()} = 2" }, function: -> { "module_function\ndef #{name.()} = 2" }, each_define: -> { "%i[#{name.()} #{name.()}].each { |one| define_method(one) { 2 } }" },
  forwardable: -> { "extend Forwardable\ndef_delegators :itself, :#{name.()}, :w" }, mattr: -> { "mattr_accessor :#{name.()}" }, delegate_missing: -> { "delegate_missing_to :itself" },
  include: -> { "include #{const.()}" }, prepend: -> { "prepend #{const.()}" }, extend: -> { "extend #{const.()}" }, extend_self: -> { "extend self" },
  concern: -> { "extend ActiveSupport::Concern" }, included: -> { "extend ActiveSupport::Concern\nincluded do\n#{BODY.(1)}\nend" }, prepended: -> { "extend ActiveSupport::Concern\nprepended do\n#{BODY.(1)}\nend" },
  class_methods: -> { "extend ActiveSupport::Concern\nclass_methods do\n#{BODY.(1)}\nend" }, class_methods_module: -> { "extend ActiveSupport::Concern\nmodule ClassMethods\n#{BODY.(2)}\nend" },
  hook_included: -> { "def self.included(base) = base.#{pick.(%w[include prepend extend])}(#{const.()})" }, hook_prepended: -> { "def self.prepended(base) = base.#{pick.(%w[include prepend extend])}(#{const.()})" }, hook_extended: -> { "def self.extended(base) = base.singleton_class.prepend(#{const.()})" },
  hook_body: -> { "def self.prepended(base)\nbase.class_eval do\n#{BODY.(1)}\nend\nend" }, own_side: -> { "class << self\n#{BODY.(1)}\nend" }, nested: -> { "module Part\n#{BODY.(1)}\nend\ninclude Part" }, nested_other: -> { "module #{mod.()}\n#{BODY.(1)}\nend" }, nested_class: -> { "class Box\ndef #{name.()} = 3\nend" },
  evaluated: -> { "module_eval do\n#{BODY.(1)}\nend" }, class_exec: -> { "class_exec { def #{name.()} = 2 }" }, instance_eval: -> { "instance_eval { def #{name.()} = 2 }" }, condition: -> { "if true\n#{BODY.(1)}\nend" }, begin: -> { "begin\n#{BODY.(1)}\nend" }, then: -> { "tap { |own| own.include(#{const.()}) }" },
  singleton_def: -> { "def self.fill(base) = base.prepend(#{const.()})" }, remove: -> { "def #{name.()} = 2\nremove_method :#{name.()}" }, constant: -> { "Part = #{mod.()}\ninclude Part" }, struct: -> { "Row = Struct.new(:#{name.()})" },
  attribute: -> { "attr_accessor :#{name.()}, :w" }, with_options: -> { "with_options(to: :class) { delegate :#{name.()} }" }, redefine: -> { "redefine_method(:#{name.()}) { 2 }" }, silence: -> { "silence_redefinition_of_method(:w)" }, thread: -> { "thread_mattr_accessor :#{name.()}" }, config: -> { "extend ActiveSupport::Autoload" }, attribute_accessor: -> { "class_attribute :#{name.()}, default: 1" },
}.except(*KNOWN).freeze
KINDS = (%i[def def define include prepend extend concern class_methods class_methods_module] + ITEMS.keys).select { ITEMS.key?(_1) }.freeze
BODY = ->(count) { Array.new(count) { ITEMS.fetch(pick.(KINDS)).call }.join("\n") }
MACRO = -> { pick.(%w[include prepend prepend prepend extend]) }
# The lines outside the modules. The receiver is not named by the text.
MIXERS = {
  unknown: -> { "Outside.pick(#{number.()}).#{MACRO.()}(#{const.()})" }, two: -> { "Outside.pick(#{number.()}).prepend(#{const.()}, #{const.()})" }, hook: -> { "ActiveSupport.on_load(:box) { #{pick.(%w[include prepend])} #{const.()} }" }, hook_it: -> { "ActiveSupport.on_load(:box) { it.prepend #{const.()} }" },
  local: -> { "kind = Outside.pick(#{number.()})\nkind.prepend(#{const.()})" }, tap: -> { "Outside.pick(#{number.()}).tap { |kind| kind.prepend(#{const.()}) }" }, new_class: -> { "Class.new(Base).include(#{const.()})" }, new_module: -> { "Module.new.include(#{const.()})" }, new_prepend: -> { "Class.new.prepend(#{const.()})" },
  sent: -> { "Outside.pick(#{number.()}).send(:prepend, #{const.()})" }, named: -> { "#{pick.(%w[Box Base M N K])}.#{MACRO.()}(#{const.()})" }, singleton: -> { "Outside.pick(#{number.()}).singleton_class.prepend(#{const.()})" }, class_eval: -> { "Outside.pick(#{number.()}).class_eval { prepend #{const.()} }" }, class_block: -> { "Outside.pick(#{number.()}).class_eval do\n#{BODY.(1)}\nend" },
  method: -> { "def fill(kind) = kind.prepend(#{const.()})\nfill(Outside.pick(#{number.()}))" }, in_class: -> { "class Base\nOutside.pick(#{number.()}).prepend(#{const.()})\nend" }, reopened: -> { "module #{mod.()}\n#{BODY.(2)}\nend" }, assigned: -> { "Kept = #{mod.()}\nOutside.pick(#{number.()}).prepend(Kept)" }, filled: -> { "#{mod.()}.fill(Outside.pick(#{number.()}))" },
  class_methods_mix: -> { "#{mod.()}::ClassMethods.include(#{const.()})" }, features: -> { "#{mod.()}.prepend_features(Outside.pick(#{number.()}))" }, refine: -> { "using(Module.new { refine(Box) { def x = 5 } })" }, each: -> { "[Outside.pick(#{number.()})].each { _1.prepend #{const.()} }" }, extended_object: -> { "Outside.pick(#{number.()}).extend(#{const.()})" },
}.except(*KNOWN).freeze

PATH = "app/models/box.rb"
Piece = Struct.new(:head, :lines, :tail) do
  def text = [head, *lines, tail].compact.join("\n")
end
CLASSES = [
  Piece.new("class Base", ["def x = 1", "def y = 1", "def self.y = 1", "def self.z = 1"], "end"),
  Piece.new("class Box < Base", ["def x = 1", "def z = 1", "def self.x = 1", "def self.z = 1"], "end"),
].freeze

program = lambda do
  mods = MODS.map { Piece.new("module #{_1}", Array.new(R.rand(1..2)) { BODY.(1) }, "end") }
  [*mods.shuffle(random: R), *CLASSES.shuffle(random: R).map { Piece.new(_1.head, _1.lines.dup, _1.tail) }, *Array.new(R.rand(1..3)) { Piece.new(nil, [MIXERS.fetch(pick.(MIXERS.keys)).call], nil) }]
end

# The lines of the defs that a call does not reach once the text is loaded.
replaced = lambda do |pieces|
  text = "#{pieces.map(&:text).join("\n")}\n"
  reader, writer = IO.pipe
  child = fork do
    reader.close
    $stderr.reopen(File::NULL)
    $stdout.reopen(File::NULL)
    # An autoloader brings a module when a line names it. A piece that raises
    # stands for a program without its last lines.
    (MODS + %w[Base]).each { |each| TOPLEVEL_BINDING.eval(each == "Base" ? "class Base; end; class Box < Base; end" : "module #{each}; end") }
    line = 1
    pieces.each do |piece|
      TOPLEVEL_BINDING.eval(piece.text, PATH, line)
    rescue Exception # rubocop:disable Lint/RescueException
      nil
    ensure
      line += piece.text.lines.size
    end
    ActiveSupport.run_load_hooks(:box, Box)
    gone = []
    text.lines.each_with_index do |line, index|
      kind = line[/\Aclass (Base|Box)( < Base)?$/, 1] and @within = kind
      @within = nil if line.start_with?("module ", "Outside", "kind")
      next unless @within && (match = line.match(/\Adef (self\.)?([xyz]) = 1$/))

      klass = Object.const_get(@within)
      object = match[1] ? klass : klass.allocate
      reached = begin
        Kernel.instance_method(:method).bind_call(object, match[2]).source_location
      rescue StandardError
        nil
      end
      gone << index + 1 unless reached == [PATH, index + 1]
    end
    writer.write(Marshal.dump(gone))
    writer.close
    exit!(0)
  end
  writer.close
  answer = reader.read
  Process.wait(child)
  answer.empty? ? [] : Marshal.load(answer)
end

given = Sigfactory::GivenNames
ask = -> (text) { Sigfactory::Redefined.places({ PATH => text }).keys.map(&:last) }
named = lambda do |text|
  given.respond_to?(:knowing) ? given.knowing(given::Known.new(sent: {}, libraries: Set.new(%w[Lib]))) { ask.(text) } : ask.(text)
end
missed = lambda do |pieces|
  text = "#{pieces.map(&:text).join("\n")}\n"
  next [] unless Prism.parse_success?(text)

  gone = replaced.(pieces)
  gone.empty? ? [] : gone - named.(text)
end

# Leaves out a piece, then a line of a piece, while the miss stays.
cut = lambda do |pieces|
  loop do
    smaller = pieces.each_index.lazy.filter_map do |index|
      less = pieces.dup.tap { _1.delete_at(index) }
      next less if missed.(less).any?

      pieces[index].lines.each_index.lazy.filter_map do |line|
        one = pieces[index].dup.tap { |piece| piece.lines = piece.lines.dup.tap { _1.delete_at(line) } }
        less = pieces.dup.tap { _1[index] = one }
        less if missed.(less).any?
      end.first
    end.first
    return pieces unless smaller

    pieces = smaller
  end
end

seen = Hash.new(0)
total = kept = held = 0
ARGV.fetch(0).to_i.times do
  pieces = program.call
  text = "#{pieces.map(&:text).join("\n")}\n"
  next unless Prism.parse_success?(text)

  total += 1
  gone = replaced.(pieces)
  said = named.(text)
  held += 1 if said.size < 8
  kept += 1 if gone.any?
  next if (gone - said).empty?

  small = cut.(pieces)
  form = small.map(&:text).join("\n")
  puts "MISS line #{missed.(small).join(", ")}", form, "--" if (seen[form.gsub(/\b[MNK]\b/, "M").gsub(/pick\(\d+\)/, "pick")] += 1) == 1 && seen.size <= 40
end
puts "#{total} programs, #{kept} replace a def, #{held} leave a def typed, #{seen.values.sum} miss in #{seen.size} forms"
