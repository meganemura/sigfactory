class Run
  def forms(list, pairs, hash, either, any, maybe, record, loose)
    json = Jt.new
    json.users(list) { |x| x.z01 }
    json.users(pairs) { |x| x.z02 }
    json.users(pairs) { |x,| x.z03 }
    json.users(pairs) { _1.z04 }
    json.users(pairs) { _1.z05; _2.z06 }
    json.users(pairs) { it.z07 }
    json.users(**hash) { |x| x.z08 }
    json.users(**record) { |x| x.z09 }
    json.users(list, **hash) { |x| x.z10 }
    json.users(either) { |x| x.z11 }
    json.users(any) { |x| x.z12 }
    json.users(maybe) { |x| x.z13 }
    json.users(Jt.new) { |x| x.z14 }
    json.users { |x| x.users(list) { |y| y.z15 } }
    json.users(loose) { |x| x.z16 }
    json.users([]) { |x| x.z17 }
    json.users(nil) { |x| x.z18 }
    json.users(list, :a) { |x| x.z19 }
    json.users(a: list) { |x| x.z20 }
    json.users(*any) { |x| x.z21 }
    json.users(list) { |x = 1| x.z22 }
    json.users(pairs) { |(a, b)| a.z23; b.z24 }
    json.users += 1
    puts json, "#{json}"
    [1].push(json)
  end
end
