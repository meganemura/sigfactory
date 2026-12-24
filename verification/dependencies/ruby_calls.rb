# frozen_string_literal: true

# Writes lib/sigfactory/names/ruby_calls.rb: the names that Ruby's own code may
# call a method by, whatever its visibility.
#
#   ruby verification/dependencies/ruby_calls.rb SOURCE...
#
# Each SOURCE is the unpacked source of one Ruby release. The name of a
# file or a folder of it is not read, only the texts.
#
# A call from C (rb_funcall and its kin) names its method by an ID, and
# does not ask whether the method is private. So the question is not which
# calls the sources make, which a reader of C would have to resolve one by
# one: it is which names they hold as an ID or hand to a conversion. That
# is more names than Ruby calls, and never fewer, but for an ID made of
# parts at run time, or by a macro of another form than PASTED. From the
# standard library's Ruby files it takes the names that a send spells.
#
# Knows the macros of the C sources. Knows nothing of sigfactory's rules.
module RubyCallsList
  TARGET = File.expand_path("../../lib/sigfactory/names/ruby_calls.rb", __dir__)

  # The folders whose code no program of an app runs, and the gems that a
  # release holds beside its own code.
  UNUSED = %r{/(?:spec|test|benchmark|tool|sample|bootstraptest|\.bundle|gems)/|-test-}

  # A call that makes an ID of a text, or takes the name of the method to
  # call as one (a conversion, an enumerator).
  INTERNS = /\b(?:\w*intern\w*|\w*CONST_ID\w*|\w*convert_type\w*|\w*enumeratorize\w*|\w*ENUMERATOR\w*)\s*\(([^;{}]*?)\)/

  # An ID that names something else than a method: a symbol the C code gives
  # back or compares, a constant, an instance variable, a struct's member.
  # The same name made an ID anywhere else still counts.
  APART = /\b(?:RB_)?(?:ID2SYM|(?:rb_)?(?:const|ivar|attr|cv|gv|struct|cvar|path2class|loc)_\w+)\s*\([^;"]*\b\w*intern\w*\s*\(\s*"[^"]*"|\bintern_sym\s*\(\s*"[^"]*"/

  # The names that marshal.c keeps as texts until it makes them IDs.
  DEFINED = /#\s*define\s+name_\w+\s+"([^"\\]+)"/

  # A macro that makes an ID of a text and the name it is given, as Ripper's
  # event tables do ("on_"#name).
  PASTED = /#\s*define\s+(\w+)\((\w+)\)[^\n]*\w*intern\w*\s*\(\s*"([^"\\]*)"\s*#\s*\2\s*\)/

  NAME = /\A[a-z_]\w*[?!=]?\z/
  SENDS = /\b(?:send|__send__)[ (]+:([a-z_]\w*[?!=]?)/

  def self.names(root)
    found = []
    Dir[File.join(root, "**/*.{c,h,y,inc,erb,rl,def}")].each do |path|
      next if path.delete_prefix(root).match?(UNUSED)

      text = File.binread(path).force_encoding(Encoding::UTF_8).scrub.gsub(%r{/\*.*?\*/}m, " ").gsub(APART, " ")
      text.scan(INTERNS) { |(arguments)| found.concat(arguments.scan(/"([^"\\]+)"/).flatten) }
      found.concat(text.scan(DEFINED).flatten)
      text.scan(PASTED) { |macro, _, start| found.concat(text.scan(/^\s*#{macro}\((\w+)\)/).map { |(name)| "#{start}#{name}" }) }
    end
    # The IDs that every Ruby makes at its start, one a line up to the operators.
    File.read(File.join(root, "defs/id.def")).split("# VM ID").first.lines.drop(2).each { found << _1.split.first.to_s }
    Dir[File.join(root, "{lib,ext}/**/*.rb"), File.join(root, "*.rb")].each { found.concat(File.binread(_1).force_encoding(Encoding::UTF_8).scrub.scan(SENDS).flatten) }
    found.grep(NAME).uniq
  end

  def self.version(root)
    text = File.read(File.join(root, "version.h")) + File.read(File.join(root, "include/ruby/version.h"))
    parts = %w[RUBY_API_VERSION_MAJOR RUBY_API_VERSION_MINOR RUBY_VERSION_TEENY].map { text[/#\s*define\s+#{_1}\s+(\d+)/, 1] }
    parts.join(".")
  end

  def self.written(roots)
    names = roots.flat_map { names(_1) }.uniq.sort - ["initialize"]
    lines = names.each_with_object([+""]) do |name, rows|
      rows << +"" if rows.last.size + name.size > 120
      rows.last << " " unless rows.last.empty?
      rows.last << name
    end
    head, rest = File.read(TARGET).split(/^    NAMES = %w\[\n.*?^    \]/m, 2)
    head = head.sub(/(?<=The sources of Ruby ).*(?= give it)/, roots.map { version(_1) }.join(" and "))
    "#{head}    NAMES = %w[\n#{lines.map { "      #{_1}\n" }.join}    ]#{rest}"
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: ruby verification/dependencies/ruby_calls.rb SOURCE..." if ARGV.empty?
  File.write(RubyCallsList::TARGET, RubyCallsList.written(ARGV.map { File.expand_path(_1) }))
end
