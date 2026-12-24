# frozen_string_literal: true

# Writes what the trial reader asks of a booted app (ancestors, the file and line that answer each name, the class
# of each constant and class variable), for one Ruby file and no Rails: snapshot.rb FILE OUT [LIBRARY...].
file, out, *libraries = ARGV
libraries.each { require _1 }
load file
name = ->(m) { m.singleton_class? ? (o = m.attached_object; Module === o ? "<#{name.(o)}>" : "<obj #{o.class}>") : Module.instance_method(:name).bind_call(m) || "#anonymous#{m.object_id}" }
shape = ->(v) {
  next({"m" => name.(v)}) if Module === v
  h = {"i" => v.class.name, "fz" => v.frozen?}
  h["e"] = v.map { |x| shape.(x) }.uniq if v.instance_of?(Array)
  h.merge!("k" => v.keys.map { |x| shape.(x) }.uniq, "v" => v.values.map { |x| shape.(x) }.uniq) if v.instance_of?(Hash)
  v.is_a?(Array) || v.is_a?(Hash) ? h : h.except("fz").merge(v.frozen? ? {"fz" => true} : {})
}
table = ->(o) {
  (o.instance_methods(false) + o.private_instance_methods(false)).uniq.filter_map { |x|
    m = o.instance_method(x)
    next unless m.owner.equal?(o)

    f, l = m.source_location
    [x, f ? [f, l, m.original_name] : 0]
  }.to_h
}
mods = {}
consts = {}
ObjectSpace.each_object(Module).reject(&:singleton_class?).each do |m|
    s = m.singleton_class
  mods[name.(m)] = {
    c: Class === m ? 1 : 0, anc: m.ancestors.map(&name), sanc: s.ancestors.map(&name), im: table.(m), sm: table.(s),
    iv: m.instance_variables.to_h { [_1.to_s, shape.(m.instance_variable_get(_1))] },
    cv: m.class_variables(false).to_h { [_1.to_s, shape.(m.class_variable_get(_1))] }
  }
  next unless Module.instance_method(:name).bind_call(m)

  m.constants(false).each do |c|
    next if m.autoload?(c, false)

    consts[(m == Object ? "" : "#{name.(m)}::") + c.to_s] = shape.(m.const_get(c, false))
  rescue NameError, LoadError then next
  end
end
File.binwrite(out, Marshal.dump({mods:, consts:, loaded: $LOADED_FEATURES.map(&:to_s)}))
