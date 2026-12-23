# frozen_string_literal: true

# Which of Ruby's own methods, those with no text of a gem or an app, give
# the type of a listed name (Sigfactory::UntypedAnswers::GIVES):
#   ruby verification/untyped_answers/native.rb > native-3.4.json
# Each class or module that defines one of the names in C is asked, on
# objects of this file and with values of this file. This is observation
# and no proof. An owner that no object here stands for is left out, and
# counts as not read.

require "json"
$VERBOSE = nil
%w[set date time bigdecimal bigdecimal/util strscan stringio pathname json openssl socket etc zlib digest digest/sha2 ostruct delegate tempfile uri weakref ripper io/console fiddle].each { require _1 }
$LOAD_PATH.unshift(File.expand_path("../../lib", __dir__))
require "sigfactory/untyped_answers"

GIVES = Sigfactory::UntypedAnswers::GIVES
CLASSES = { "bool" => [TrueClass, FalseClass], "String" => [String], "Integer" => [Integer] }.freeze
# The object that Ruby hands a time zone of the program, which is gone after.
ZONED = []
Time.at(0, in: Object.new.tap { |zone| zone.define_singleton_method(:utc_to_local) { |time| ZONED << time; time } })
# No code of a program gets hold of the first. Every method of the second
# raises.
HELD = %w[NameError::message Ractor::MovedObject].freeze
KEY = OpenSSL::PKey::EC.generate("prime256v1")
CERTIFICATE = OpenSSL::X509::Certificate.new.tap { |c| c.subject = c.issuer = OpenSSL::X509::Name.parse("/CN=a"); c.public_key = KEY; c.serial = 1; c.not_before = Time.now; c.not_after = Time.now + 9; c.sign(KEY, "SHA256") }
SESSION = UNIXSocket.pair.then do |near, far|
  served = OpenSSL::SSL::SSLSocket.new(far, OpenSSL::SSL::SSLContext.new.tap { |context| context.cert, context.key = CERTIFICATE, KEY })
  asking = OpenSSL::SSL::SSLSocket.new(near, OpenSSL::SSL::SSLContext.new)
  Thread.new { served.accept }.tap { asking.connect }.join
  asking.session
end
Point = Struct.new(:x, :y)
Spot = Data.define(:x, :y)
FILE = File.open(__FILE__)
ARGV.replace([__FILE__])
ARGF.readline
QUEUE = Thread::Queue.new([1])
TICKS = Thread::SizedQueue.new(3)

VALUES = [
  nil, true, false, 0, 3, -7, 2**70, 0.0, 1.5, -2.5, Float::NAN, Float::INFINITY, 3/2r, Complex(1, 2), Complex(1, 0), BigDecimal("1.5"), BigDecimal("NaN"), "", "abc", "12", [99, 97, 102, 255].pack("C*").force_encoding("UTF-8"), :abc, :"",
  [], [1, 2], [nil], [[1, 2], [3, 4]], {}, { a: 1 }, { "a" => nil }, 1..3, (1..), ("a".."c"), (1.0...2.0), 1.step(9, 2), Set[], Set[1, 2], /a/, /a/ =~ "a" ? $~ : nil,
  Time.now, Time.now.utc, Date.today, DateTime.now, Point.new(1, 2), Spot.new(x: 1, y: 2), StandardError.new("a"), StandardError.new, NameError.new("a", :b), KeyError.new("k"),
  Object, Comparable, Point, Class.new, Module.new, Object.new, main = self, 1.method(:+), Integer.instance_method(:+), proc { 1 }, lambda { |x| x }, :upcase.to_proc,
  Random.new(1), Encoding::UTF_8, Encoding::Converter.new("UTF-8", "EUC-JP"), Fiber.new { 1 }, Thread.current, caller_locations(0).first, FILE, FILE.stat, File, Dir, FileTest, Pathname("/tmp"), Pathname(""), StringIO.new("a"), StringScanner.new("ab"),
  QUEUE, TICKS, ObjectSpace::WeakMap.new, ObjectSpace::WeakKeyMap.new, Process.wait2(fork { exit!(0) }).last, ARGF, ENV, IO::Buffer.new(8), [1, 2].each, [1, 2].lazy, Enumerator::Chain.new([1], [2]), Enumerator::Yielder.instance_method(:<<), binding, Process.clock_gettime(Process::CLOCK_MONOTONIC),
  Digest::SHA256.new, Digest::MD5.new, OpenSSL::Digest.new("SHA256"), OpenSSL::HMAC.new("k", "SHA256"), OpenSSL::BN.new(5), OpenSSL::BN.new(-5), OpenSSL::X509::Name.parse("/CN=a"), CERTIFICATE, OpenSSL::X509::Request.new.tap { |r| r.subject = OpenSSL::X509::Name.parse("/CN=a"); r.public_key = KEY; r.sign(KEY, "SHA256") },
  KEY, KEY.group, KEY.public_key, OpenSSL::PKey::RSA.new(1024), OpenSSL::ASN1::ObjectId.new("CN"), OpenSSL::X509::CRL.new.tap { |c| c.issuer = OpenSSL::X509::Name.parse("/CN=a"); c.last_update = c.next_update = Time.now; c.sign(KEY, "SHA256") }, OpenSSL::Config.parse("a=b"),
  SESSION, OpenSSL::PKCS7.sign(CERTIFICATE, KEY, "a"), OpenSSL::PKey::DSA.new(1024), OpenSSL::PKey::DH.new("ffdhe2048".then { OpenSSL::PKey.generate_parameters("DH", "group" => _1).to_der }),
  OpenSSL::Netscape::SPKI.new.tap { |spki| spki.public_key = KEY; spki.sign(KEY, "SHA256") }, Fiddle::Closure::BlockCaller.new(Fiddle::TYPE_INT, []) { 1 },
  Addrinfo.tcp("127.0.0.1", 80), Socket::Option.bool(:INET, :SOCKET, :KEEPALIVE, true), Etc.getpwuid, (catch(:a) { throw(:b) } rescue $!), Fiddle::Pointer.malloc(8, Fiddle::RUBY_FREE), Fiddle.dlopen(nil), (Integer("x") rescue $!), (raise(NameError.new("m", :n)) rescue $!),
  *ZONED, Object.new.extend(FileTest), OpenStruct.new(a: 1), Zlib::Deflate.new, Ractor, GC, Process, Kernel, Signal, ObjectSpace, RubyVM, TracePoint.new(:line) { nil }
].freeze
# What a method may be handed, and nothing at all.
ARGUMENTS = [[], *[nil, true, 0, 3, -1, 1.5, 3/2r, 2**70, BigDecimal("2"), "abc", "", "a", :abc, [1, 2], [], { a: 1 }, {}, 1..3, Set[1], /a/, Object, Comparable, Time.now, Date.today, Object.new, OpenSSL::BN.new(5), KEY.group, KEY.public_key, CERTIFICATE, SESSION, OpenSSL::X509::Name.parse("/CN=a"), Digest::SHA256.new, FILE, __FILE__, Pathname("/tmp"), 1.method(:+), Random.new(1), Process.last_status].map { [_1] }].freeze

def own(module_, name)
  return unless module_.method_defined?(name, false) || module_.private_method_defined?(name, false)

  place = module_.instance_method(name).source_location
  place.nil? || place.first.start_with?("<internal:")
end

owners = Hash.new { |all, name| all[name] = {} }
modules = ObjectSpace.each_object(Module).to_a
GIVES.each do |name, type|
  classes = CLASSES.fetch(type)
  modules.each do |module_|
    next unless own(module_, name.to_sym)

    held = module_.singleton_class? ? [module_.attached_object] : VALUES
    kinds = held.select { |value| Kernel.instance_method(:singleton_class).bind_call(value).ancestors.include?(module_) rescue Kernel.instance_method(:is_a?).bind_call(value, module_) }
    # A range with no end is asked nothing that walks it.
    kinds.reject! { _1.is_a?(Range) && _1.end.nil? } if module_ == Enumerable
    said = kinds.product(ARGUMENTS, [nil, proc { |*| true }]).filter_map do |value, given, block|
      found = module_.instance_method(name).bind_call(value, *given, &block)
      found.nil? ? NilClass : Kernel.instance_method(:class).bind_call(found)
    rescue StandardError, NotImplementedError, NoMatchingPatternError
      nil
    end.uniq
    next owners[name][module_.name] = "type" if HELD.include?(module_.name)
    next if said.empty?

    shown = module_.singleton_class? ? "#{module_.attached_object}." : module_.name || next
    owners[name][shown] = (said - classes).empty? ? "type" : (said - classes == [NilClass] ? "nil" : "other")
    first = module_.instance_method(name).original_name.to_s
    owners[name][shown] += " #{first}" unless first == name
  end
end
puts JSON.pretty_generate(ruby: RUBY_VERSION, owners: owners.transform_values { _1.sort.to_h })
$stdout.flush
exit!(0)
