# frozen_string_literal: true

# Asks the trial reader and sigfactory for the type of one method in each form of forms/*.rb, beside the class the
# method gives when it runs. A form is [name, source, expression] or [name, source, expression, target]; the target
# is Q#get where none is given. A name that starts with "control" is the same shape with no trap in it.
#
#   READER=<folder of ev.rb> CHECKOUT=<sigfactory> ruby run.rb FILE... [--only WORD] [--no-main]
require "tmpdir"
require "open3"
require "rbconfig"
require "etc"
require "json"
here = __dir__
checkout = ENV.fetch("CHECKOUT")
only = ARGV.include?("--only") ? ARGV.delete_at(ARGV.index("--only") + 1).tap { ARGV.delete("--only") } : nil
main = !ARGV.delete("--no-main")
ruby = RbConfig.ruby
forms = ARGV.flat_map { |f| eval(File.read(f), TOPLEVEL_BINDING, f) } # rubocop:disable Security/Eval
forms = forms.select { _1[0].match?(only) } if only
queue = Queue.new
forms.each_with_index { |f, i| queue << [i, f] }
queue.close
rows = {}
ask = <<~'R'
  ENV["STRICT"] = "1"
  require File.join(ENV.fetch("READER"), "ev")
  snap, root, target = ARGV
  Thread.new do
    e = Ev.new(snap, Dir[File.join(root, "sig")])
    e.files = Dir["#{root}/lib/**/*.rb"]
    e.appfiles = e.files
    e.templates = []
    results = File.join(root, ".sigfactory/results.json")
    rows = File.exist?(results) ? JSON.parse(File.read(results))["parameters"].to_a : []
    e.seen = rows.select { _1["reason"] =~ /\Athe value passed at \S+ is untyped/ }.to_h { [[_1["owner"].delete_prefix("::"), _1["method"].delete_prefix("self."), _1["parameter"].delete_prefix("*")], 1] }
    e.trace = ENV["D"]&.to_i
    if target =~ /\A(\S+) (@\w+)\z/ then puts e.show(e.ivplace($1, $2.to_sym))
    else
      target =~ /\A(.*)([#.])([^#.]+)\z/
      c, s, m = $1, $2 == ".", $3.to_sym
      puts e.show(e.place(c, s, m, e.ptypes(c, s, m)))
    end
  end.join
R
Array.new(Etc.nprocessors) {
  Thread.new do
    while (i, (name, source, expression, target) = queue.pop)
      target ||= "Q#get"
      Dir.mktmpdir do |root|
        Dir.mkdir("#{root}/lib")
        file = "#{root}/lib/probe.rb"
        File.write(file, source)
        File.write("#{root}/probe.gemspec", %(Gem::Specification.new { |s| s.name = "probe" }\n))
        real, = Open3.capture2e(ruby, "-W0", "-e", %(require "json"; load ARGV[0]; v = (#{expression}); puts "\\n" + (Module === v ? "singleton(\#{v})" : v.class.name).to_s), file)
        real = real.lines.last.to_s.strip[0, 60]
        written = nil
        if main
          Dir.mkdir("#{root}/config")
          File.write("#{root}/Steepfile", %(target :lib do\n  check "lib"\n  signature "sig"\nend\n))
          File.write("#{root}/config/sigfactory.rb", "Sigfactory.infer_types = #{ENV["BARE"] != "1"}\n")
          system(ruby, "-W0", "-I#{checkout}/lib", "#{checkout}/exe/sigfactory", "rbs", chdir: root, out: File::NULL, err: File::NULL)
          results = File.exist?(kept = "#{root}/.sigfactory/results.json") ? JSON.parse(File.read(kept)) : {"methods" => [], "variables" => []}
          owner, separator, member = target.match(/\A(.*?)([#. ])([^#.]+)\z/).captures
          row = results[separator == " " ? "variables" : "methods"].find { |r|
            r["owner"] == "::#{owner}" && r["name"] == member && (separator == " " || r["singleton"] == (separator == "."))
          }
          written = row ? (row["type"].to_s.include?("untyped") || row["type"].nil? ? "untyped: #{row["reason"]}" : row["type"]) : "no row"
        end
        snap = "#{root}/snap.bin"
        said, st = Open3.capture2e(ruby, "-W0", *(ENV["LOOKUP"] ? ["-r", "json", "-r", "forwardable", "-r", "set", "-r", ENV["LOOKUP"], "-r", file, "-e", "Sigfactory::Lookup.write(ARGV[0])", snap] : ["#{here}/snapshot.rb", file, snap, "json", "forwardable", "set"]))
        read, = st.success? ? Open3.capture2e(ruby, "-W0", "-rjson", "-e", ask, snap, root, target) : ["no snapshot: #{said.lines.first}"]
        read = read.lines.reject { |l| l.start_with?("BOT from", " ") && !ENV["D"] }.join.strip
        rows[i] = [name, real, read, written]
      end
    end
  end
}.each(&:join)
verdict = lambda do |real, type|
  next "open" if type.to_s.start_with?("untyped", "no row") || type.nil?
  next "ERROR" if type.match?(/\.rb:\d+|Error/)

  names = type.gsub(/\[[^\[\]]*\]/, "").gsub(/\[[^\[\]]*\]/, "").split(/[|\s()&?]+/).map { _1.delete_prefix("::") }
  names += %w[TrueClass FalseClass] if names.include?("bool")
  names += %w[NilClass] if names.include?("nil") || type.end_with?("?")
  names += %w[TrueClass] if names.include?("true")
  names += %w[FalseClass] if names.include?("false")
  real.start_with?("singleton") ? (type.include?(real.delete_prefix("singleton(").delete_suffix(")")) ? "ok" : "WRONG") : (names.include?(real) ? "ok" : "WRONG")
end
rows.sort.each { |_, (n, real, read, written)|
  puts [n.ljust(34), real.ljust(12), "reader #{verdict.(real, read)}: #{read[0, 90]}".ljust(70), ("main #{verdict.(real, written)}: #{written.to_s[0, 110]}" if main)].join(" | ")
}
