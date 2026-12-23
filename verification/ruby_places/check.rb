# The findings one by one, with values that apps have.
def t(s) = (r = eval(s); puts "ran     #{s} => #{r.inspect[0, 60]}") rescue puts("raised  #{s} => #{$!.class} #{$!.message[0, 60]}")
require "active_support/all" if ARGV[0]
require "tzinfo" if ARGV[0]
S = Class.new { def initialize(s) = @s = s; def to_str = @s }
C = Class.new { def coerce(o) = [o, 2] }
DM = Class.new { def divmod(o) = [1, 0] }
AB = Class.new { def abs = 1/2r }
File.write("f1", "abcdef")
f = File.open("f1"); $f = f
t '$f.seek(0, :SET)'; t '$f.seek(0, :END)'; t '$f.sysseek(0, :SET)'
t 'Time.at(0).getlocal("+09:00")'; t 'Time.at(0).getlocal("UTC")'; t 'Time.at(0).localtime(S.new("+09:00"))'
t 'Time.gm(2026, S.new("jan"))'; t 'Time.new(S.new("2026-01-02 03:04:05"))'
t 'File.realpath("/tmp", Object.new)'; t 'File.realdirpath("/tmp", Object.new)'; t 'File.expand_path("/tmp", Object.new)'
t '7.ceildiv(C.new)'; t '(3/2r) % C.new'; t '1.5.rationalize(AB.new)'; t '1.coerce(S.new("1.5"))'; t '1.5.coerce(S.new("1.5"))'
t '$f.timeout = DM.new'; t 'IO.pipe[0].timeout = DM.new'; t 'IO.pipe[0].wait_readable(DM.new)'
t '1.gcd(2.0)'; t '{ 1.5 => 1 }.key?(Float::NAN)'; t '"abc".split(Object.new, 1)'; t '"a".encode("UTF-8", nil)'
if ARGV[0]
  t 'Time.at(0).getlocal(ActiveSupport::TimeZone["Asia/Tokyo"])'; t 'Time.at(0).localtime(ActiveSupport::TimeZone["Asia/Tokyo"])'; t 'Time.at(0).getlocal(TZInfo::Timezone.get("Asia/Tokyo"))'
  t '7.ceildiv(2.seconds)'; t '(3/2r) % 2.seconds'; t '(3/2r).divmod(2.seconds)'; t '1.5.rationalize(1.second)'; t 'IO.pipe[0].timeout = 5.seconds'; t 'IO.pipe[0].wait_readable(0.seconds)'
  t '[1].first(1.second)'; t '1.gcd(2.seconds)'; t 'sleep(0.seconds)'; t '1.coerce(2.seconds)'; t '2.0 + 2.seconds'; t '"a" * 2.seconds'; t 'Time.at(2.seconds)'; t '"%d".then { format(_1, 1) }'; t 'Rational(1,2).coerce(2.seconds)'; t 'Integer(1).pow(2, 3.seconds)'
  t '"a".html_safe + 1.to_s'; t '"abc".html_safe.start_with?(/a/)'; t '{}.with_indifferent_access.key?(Object.new)'
end
