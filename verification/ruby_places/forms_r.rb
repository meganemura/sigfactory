load File.join(__dir__, "forms.rb")
FORMS.reject! { |n, _| n !~ /^A control/ }
FORMS.merge!(
  "R =~" => $e.('"abc" =~ x'), "R union" => $e.('Regexp.union(x)'), "R Hash" => $e.('Hash(x)'), "R m[]" => $e.("m = /a/.match(\"a\")\n  m ? m[x] : raise(\"a\")"),
  "R wait" => $e.('$stdin.wait_readable(x)'), "R putc" => $e.('$stdout.putc(x)'), "R intersect" => $e.('Set[1].intersect?(x)'), "R overlap" => $e.('(1..2).overlap?(x)'),
  "R encode" => $e.('"abc".encode(x)'), "R glob" => $e.('Dir.glob(x)'), "R File.join" => $e.('File.join(x)'), "R exist" => $e.('File.exist?(x)'), "R at" => $e.('Time.at(x)'), "R gcd" => $e.('1.gcd(x)'),
  "R Array.new" => $e.('Array.new(x)'), "R plus" => $e.('1 + x'), "R slice sym" => $e.(':abc[x]'), "R scan" => $e.('"abc".scan(x)'), "R append_as_bytes" => $e.('"abc".dup.append_as_bytes(x)'), "R start_with" => $e.('"abc".start_with?(x)'), "R and" => $e.('[1] & x'), "R coerce" => $e.('1.coerce(x)'), "R deconstruct" => $e.('Time.at(0).deconstruct_keys(x)')
)
