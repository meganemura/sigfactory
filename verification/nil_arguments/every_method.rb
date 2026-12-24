# frozen_string_literal: true

# Calls the public methods of Ruby's own classes with a nil, or a plain value, in place of each
# argument, and prints the ones that give a value outside the type that rule G18 of the hand-off
# keeps. Ruby decides, no list of names. Run it with a checkout that holds the rule:
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby -W0 -I<checkout>/lib every_method.rb
#
# It takes about a minute. It leaves out the methods that stop the process, wait, or write outside
# a temporary folder (LEFT_OUT), so those are read by hand.
require "rbs"
require "rbs/test"
require "timeout"
require "tmpdir"
require "stringio"
require "sigfactory/checker/overloads"
require "sigfactory/checker/nil_arguments"
LIBRARIES = %w[bigdecimal cgi cgi-escape csv date delegate digest erb etc fileutils find forwardable ipaddr json logger monitor net-http objspace observable open3 openssl optparse
               ostruct pathname pstore psych random-formatter ripper securerandom shellwords singleton socket strscan tempfile time timeout tmpdir tsort uri weakref yaml zlib].freeze
FILES = { "net-http" => "net/http", "random-formatter" => "random/formatter", "cgi-escape" => "cgi/escape" }.freeze
loader = RBS::EnvironmentLoader.new
LIBRARIES.each do |name|
  loader.add(library: name, version: nil) if loader.has_library?(library: name, version: nil)
  require FILES.fetch(name, name)
rescue LoadError
  nil
end
BUILDER = RBS::DefinitionBuilder.new(env: RBS::Environment.from_loader(loader).resolve_type_names)
Dir.chdir(Dir.mktmpdir)
File.write("f", "a,b\n1,2\n")
# Each is a text, so that one library that is not there costs its own object alone.
OBJECTS = <<~RUBY.lines.filter_map { |line| eval(line) rescue nil }.flatten(1).freeze
  ["a b", "12", "", 5, 0, 1.5, 3r, 2i, :a, true, nil, 1..3, "a".."c", /a/, "ab".match(/a/), Object.new]
  [[1, 2], ["a", "b"], [], { a: 1 }, {}, Set[1, 2], [1, 2].each, [1, 2].lazy, Struct.new(:a).new(1), ENV]
  [Time.now, Date.new(2020), DateTime.now]
  [StringIO.new("a"), File.open("f"), Dir.new("."), File.stat("f"), Tempfile.new]
  [Pathname.new("f"), URI("http://a.example/b?c=1"), URI("mailto:a@b.c"), IPAddr.new("10.0.0.1")]
  [Random.new(1), Thread.current, Mutex.new, Queue.new, Monitor.new, Fiber.new { 1 }, binding, RuntimeError.new("a"), Encoding::UTF_8, Encoding::Converter.new("UTF-8", "EUC-JP")]
  [proc { 1 }, "a".method(:upcase), String.instance_method(:upcase), Module.new, ObjectSpace::WeakMap.new, ObjectSpace::WeakKeyMap.new]
  BigDecimal("1.5")
  [Digest::SHA256.new, Zlib::Deflate.new, StringScanner.new("a b"), Logger.new(StringIO.new), ERB.new("a")]
  [Net::HTTP.new("a"), Net::HTTP::Get.new("/"), OptionParser.new]
  [CSV.new("a,b"), CSV::Row.new(["a"], [1]), CSV::Table.new([])]
  [OpenStruct.new(a: 1), PStore.new("p"), JSON::State.new]
  [OpenSSL::Digest.new("SHA256"), OpenSSL::HMAC.new("a", "SHA256"), OpenSSL::Cipher.new("aes-128-cbc"), OpenSSL::BN.new(5)]
  [GC, Math, Process, Kernel, Marshal, ObjectSpace, Signal, Warning, Comparable, Enumerable]
  [String, Time, File, Dir, IO, Struct, Regexp, Array, Hash, Integer, Float, Symbol, Range, Proc, Exception, Class, Encoding, Thread, Rational, Complex, Data, Enumerator, Random]
  [Etc, FileUtils, JSON, Psych, SecureRandom, Shellwords, Zlib, URI, CGI, Open3, Timeout, Find, ERB::Util, ERB, Digest, Digest::SHA256, OpenSSL, Net::HTTP]
  [Date, DateTime, Pathname, Set, StringIO, Tempfile, BigDecimal, IPAddr, OptionParser, Logger, StringScanner, Addrinfo, Encoding::Converter]
  CSV
  OpenStruct
RUBY
LEFT_OUT = /\A(exit!?|abort|fork|exec|sleep|gets|readlines?|kill|stop|pause|syscall|trap|daemon|raise|fail|throw|join|select|system|spawn|`|test|chroot|initialize|detach|wait\w*|setsid|setp\w+|set\w*id|initgroups|
  load|autoload|require\w*|srand|binding|pop|shift|deq|chdir|delete|unlink|rm\w*|remove\w*|undef_method|define_\w+|alias_method|\w+_eval|\w+_exec|dup2|reopen|close\w*|sysopen|private\w*|public|protected|module_function|
  p|puts|print\w*|pp|putc|write|syswrite|write_nonblock|open|popen\w*|pipeline\w*|capture\w*|getaddrinfo|start|get\w*|stress=|callcc|set_trace_func|compact|verify\w*|for_fd|ioctl|fcntl|flock|at_exit|refine|using|
  prepend\w*|include|extend|append_features|const_\w+|class_variable_\w+|attr\w*|trace\w*|dump_all|dump_shapes|reachable\w*|tcp\w*|udp\w*|unix\w*|copy_stream|mkfifo|install\w*|cp\w*|mv|move|ln\w*|touch|mkdir\w*|ch\w+|
  copy\w*|cd|link\w*|symlink|rename|default_external=|default_internal=|argv0=|warmup|setrlimit|\w*gid=|\w*uid=|maxgroups=|value|resume|transfer|wakeup|run|lock|unlock|synchronize|mon_\w*|connect|finish|request|
  ignore\w*|pread|foreach|cycle|lazy|each_entry|slice_\w+|chunk_while|disable|enable|abort_on_exception=|pass)\z/x
VALUES = [nil, "1", 1, 1.5, :a, "zz"].freeze
fitting = lambda do |type|
  case type.to_s
  when /int|Integer|real|Numeric/ then 1
  when /string|String|path/ then "f"
  when /sym/i then :a
  when /float/i then 1.0
  when /array/i then [1]
  when /Hash/ then {}
  when /Regexp/ then /a/
  when /Range/ then 0..1
  when /encoding/i then "UTF-8"
  when /IO/ then StringIO.new("a")
  when /Time/ then Time.now
  when /Date/ then Date.new(2020)
  when /bool/ then true
  when /class|module/i then Object
  else 1
  end
end
overload = lambda do |method_type, index|
  function = method_type.type
  block = method_type.block && (method_type.block.required ? "required" : "optional")
  returns = method_type.type_params.empty? ? function.return_type.to_s : "#{Sigfactory::Overloads::GENERIC} #{index}>"
  any = function.is_a?(RBS::Types::UntypedFunction)
  positionals = any ? [0, 0, true] : [function.required_positionals.size + function.trailing_positionals.size, function.optional_positionals.size, !function.rest_positionals.nil?]
  keywords = any ? [[], [], true] : [function.required_keywords.keys.map(&:to_s), function.optional_keywords.keys.map(&:to_s), !function.rest_keywords.nil?]
  Sigfactory::Overloads::Overload.new(required: positionals[0], optional: positionals[1], rest: positionals[2], required_keywords: keywords[0], optional_keywords: keywords[1], rest_keywords: keywords[2],
                                      block:, returns:, any:, yields: Sigfactory::Overloads.yields(method_type))
end
found = Hash.new { |all, key| all[key] = [] }
asked = Set.new
calls = 0
OBJECTS.each do |object|
  whole = object.is_a?(Module)
  holder = whole ? object : object.class
  next if holder.name.nil?

  name = RBS::TypeName.parse("::#{holder.name}")
  next if !BUILDER.env.module_name?(name)

  name = BUILDER.env.normalize_module_name(name)
  methods = (whole ? BUILDER.build_singleton(name) : BUILDER.build_instance(name)).methods
  checker = RBS::Test::TypeCheck.new(self_class: holder, builder: BUILDER, sample_size: 5, unchecked_classes: [], instance_class: holder, class_class: holder.singleton_class)
  methods.each do |called, method|
    next if called.match?(LEFT_OUT) || !method.public? || !asked.add?([holder, whole, called, whole ? nil : object])

    overloads = method.method_types.each_with_index.map { overload.(_1, _2) }
    method.method_types.each do |type|
      function = type.type
      next if function.is_a?(RBS::Types::UntypedFunction)

      places = [*function.required_positionals, *function.optional_positionals, *function.rest_positionals, *function.trailing_positionals]
      fewest = function.required_positionals.size + function.trailing_positionals.size
      keywords = function.required_keywords.transform_values { fitting.(_1.type) }
      trials = (fewest..places.size).flat_map do |count|
        taken = places.first(count)
        given = taken.map { fitting.(_1.type) }
        taken.each_index.flat_map { |at| VALUES.map { |value| [given.dup.tap { |all| all[at] = value }, keywords] } } + [[Array.new(count), keywords]] +
          [*function.required_keywords.keys, *function.optional_keywords.keys].flat_map { |key| VALUES.map { |value| [given, keywords.merge(key => value)] } }
      end
      trials.uniq.each do |arguments, options|
        next if arguments.empty? && options.empty?

        shape = Sigfactory::Overloads::Call.new(positionals: arguments.size, splat: false, keywords: options.keys.map(&:to_s), keyword_splat: false, block: !type.block.nil?)
        next unless Sigfactory::NilArguments.settled?(overloads, [shape])

        returns = method.method_types.zip(overloads).find { |_, each| Sigfactory::Overloads.reachable?(each, shape) }.first.type.return_type
        next if %w[void untyped top].include?(returns.to_s)

        calls += 1
        receiver = whole ? object : (object.dup rescue object)
        value = begin
          Timeout.timeout(1) { type.block ? receiver.public_send(called, *arguments, **options) { |*each| each.first } : receiver.public_send(called, *arguments, **options) }
        rescue Exception
          next
        end
        held = begin
          Timeout.timeout(0.5) { checker.value(value, returns) }
        rescue Exception
          true
        end
        next if held

        place = method.defs.last.member.location&.buffer&.name.to_s
        found[["#{method.implemented_in || method.defined_in}#{whole ? "." : "#"}#{called}", returns.to_s, Sigfactory::NilArguments.rubys?(place)]] <<
          [[*arguments, *options.values].include?(nil), "#{called}(#{[*arguments.map(&:inspect), *options.map { |key, each| "#{key}: #{each.inspect}" }].join(", ")}) => #{value.inspect[0, 50]}"]
      end
    end
  rescue StandardError
    next
  end
end
found.sort_by { |(method, returns, _), _| [method, returns] }.each do |(method, returns, _), rows|
  nils, others = rows.partition(&:first)
  puts "#{method} -> #{returns}: #{[*nils.map(&:last).uniq.first(1), *others.map(&:last).uniq.first(1)].join("; ")}"
end
puts "#{found.size} methods of #{asked.size}, #{calls} calls"
