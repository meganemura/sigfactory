# frozen_string_literal: true

# Random classes whose instance variables read each other, in one plain project: sigfactory types them, then
# each class runs random orders of its methods, and every value a variable or a method gives is held to the
# type written for it. With LISTS=1 two of the variables hold lists, which change through several names.
#
#   ruby random_cycles.rb CHECKOUT FOLDER SEED [FAMILIES]
require "fileutils"
require "json"
require "open3"
require "rbconfig"

VARS = %w[a b c d].freeze

# One family: a module, a class, a class below it, and a class beside it, with names of its own.
class Family
  attr_reader :name

  def initialize(random, at, lists)
    @random = random
    @at = at
    @lists = lists
    @name = "Fam#{at}"
    @deep = random.rand(0..5)
  end

  def pick(list) = list[@random.rand(list.size)]
  def var = "@#{pick(VARS)}#{@at}"
  def reader = "get_#{pick(VARS)}#{@at}"

  def first
    pick(["1", "\"s\"", ":s", "nil", "2.5", "late#{@at}", "late#{@at}", "late#{@at}", "Tag.new(#{@random.rand(3)})", "[1]", "{ k: 1 }"])
  end

  def list = pick(["@l#{@at}", "@l#{@at}", "@m#{@at}", "rows#{@at}", "(x = @l#{@at})", "(@m#{@at} || @l#{@at})", "same#{@at}(@l#{@at})"])

  def element
    "#{list}.#{pick(["last", "first", "sample", "size", "map { |x| x }.last", "find { |x| x }", "reduce { |a, _| a }", "dup.pop", "to_a[0]", "each { |x| break x }"])}"
  end

  def change
    pick(["#{list} << #{value(2)}", "#{list}.push(#{value(2)})", "add#{@at}(#{list}, #{value(2)})", "@l#{@at} = [#{value(2)}]", "@m#{@at} = #{list}",
          "#{list}.concat([#{value(2)}])", "#{list}.map! { #{value(2)} }", "y = #{list}\n    y << #{value(2)}", "#{list}.each { |x| #{var} = x }",
          "y = #{element}\n    #{var} = y", "Holder.new(#{list}).put(#{value(2)})", "keep#{@at}(#{element})", "keep#{@at}(#{value(2)})", "#{var} = #{element}"])
  end

  def value(deep = 0)
    return element if @lists && @random.rand(8).zero?

    case @random.rand(deep > 2 ? 5 : 20)
    when 0, 1 then first
    when 2, 3 then var
    when 4 then reader
    when 5 then "#{var}.dup"
    when 6 then "#{var}.to_s"
    when 7 then "(#{value(deep + 1)} || #{value(deep + 1)})"
    when 8 then "(#{var} ? #{value(deep + 1)} : #{value(deep + 1)})"
    when 9 then "(#{var} && #{value(deep + 1)})"
    when 10 then "#{var}&.itself"
    when 11 then "[#{value(deep + 1)}].first"
    when 12 then "step_#{pick(VARS)}#{@at}"
    when 13 then "same#{@at}(#{value(deep + 1)})"
    when 14 then "#{var}.then { |x| #{pick(["x", "x || #{value(deep + 1)}", "[x].last"])} }"
    when 15 then "Tag.of(#{value(deep + 1)})"
    when 16 then "(begin; #{var}.size; rescue StandardError; #{value(deep + 1)}; end)"
    when 17 then "Tag.new(1).name"
    when 18 then "(#{var}.is_a?(String) ? #{value(deep + 1)} : #{var})"
    else var
    end
  end

  def write
    return change if @lists && @random.rand(5) < 3

    case @random.rand(9)
    when 0 then "#{var} ||= #{value}"
    when 1 then "#{var} = #{value} if #{var}"
    when 2 then "#{var} = #{value} unless #{var}"
    when 3 then "#{var}, #{var} = #{value}, #{value}"
    when 4 then "x = #{value}\n    #{var} = x"
    when 5 then "[0].each { #{var} = #{value} }"
    else "#{var} = #{value}"
    end
  end

  def body = Array.new(@random.rand(1..3)) { write }.join("\n    ")

  def text
    steps = Array.new(@random.rand(2..6)) { |i| "  def go#{i}_#{@at}\n    #{body}\n  end\n" }
    readers = VARS.map { |v| "#{"  attr_reader :#{v}#{@at}\n" if @random.rand(2).zero?}  def get_#{v}#{@at} = @#{v}#{@at}\n" }
    chain = (0...@deep).map { |i| "  def late#{i}_#{@at} = #{i.zero? ? pick(["Tag.new(1).name", "Tag.new(2)", "3", ":t"]) : "late#{i - 1}_#{@at}"}\n" }
    chain << "  def late#{@at} = #{@deep.zero? ? "Tag.new(1).name" : "late#{@deep - 1}_#{@at}"}\n"
    helps = VARS.map { |v| "  def step_#{v}#{@at} = #{value(1)}\n" }
    helps << "  def same#{@at}(x) = x\n"
    helps << "  def rows#{@at} = @l#{@at}\n  def add#{@at}(to, x) = to << x\n  def keep#{@at}(x) = #{var} = x\n" if @lists
    places = steps.group_by { @random.rand(4) }
    made = @lists || @random.rand(2).zero? ? "  def initialize\n#{"    @l#{@at} = #{pick(["[]", "[1]", "[\"s\", 1]", "[late#{@at}]"])}\n" if @lists}    #{body}\n  end\n" : ""
    over = @random.rand(3).zero? ? pick(["  def late#{@at} = #{first.sub("late#{@at}", "7")}\n", "  def step_a#{@at} = #{value(1)}\n", "  def get_b#{@at} = #{value(1)}\n"]) : ""
    <<~RUBY
      module #{@name}Part
      #{places.fetch(1, []).join}end
      class #{@name}
        include #{@name}Part
      #{made}#{readers.join}#{chain.join}#{helps.join}#{places.fetch(0, []).join}end
      class #{@name}Low < #{@name}
      #{places.fetch(2, []).join}#{over}end
      class #{@name}Side < #{@name}
      #{places.fetch(3, []).join}end
    RUBY
  end
end

checkout, folder, seed, count = ARGV
random = Random.new(Integer(seed))
families = Array.new(Integer(count || 12)) { |i| Family.new(random, i, ENV["LISTS"] == "1") }
abort "#{folder} exists" if File.exist?(folder)
FileUtils.mkdir_p(["#{folder}/lib", "#{folder}/config"])
File.write("#{folder}/probe.gemspec", "Gem::Specification.new { |s| s.name = \"probe\"; s.version = \"0.1\"; s.files = Dir[\"lib/**/*.rb\"] }\n")
tag = "class Tag\n  def initialize(n) = @n = n\n  def name = \"t\"\n  def self.of(x) = x ? \"o\" : 4\nend\n"
File.write("#{folder}/lib/tag.rb", "#{tag}class Holder\n  def initialize(rows) = @rows = rows\n  def put(x) = @rows << x\nend\n")
families.each { |f| File.write("#{folder}/lib/#{f.name.downcase}.rb", f.text) }
exe = [RbConfig.ruby, "-I#{checkout}/lib", "#{checkout}/exe/sigfactory"]
env = { "BUNDLE_GEMFILE" => "#{checkout}/Gemfile" }
out, ok = Open3.capture2e(env, "bundle", "exec", *exe, "init", chdir: folder)
abort "init: #{out}" unless ok.success?
File.write("#{folder}/config/sigfactory.rb", "\nSigfactory.infer_types = true\n", mode: "a")
out, ok = Open3.capture2e(env, "bundle", "exec", *exe, "rbs", chdir: folder)
abort "rbs: #{out[-600..]}" unless ok.success?
File.write("#{folder}/names.json", JSON.generate(families.map(&:name)))
exec(env, "bundle", "exec", RbConfig.ruby, "-W0", File.join(__dir__, "hold_values.rb"), folder, seed)
