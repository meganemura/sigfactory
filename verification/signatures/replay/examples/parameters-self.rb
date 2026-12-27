require "action_controller"
class Fields < ActionController::Parameters;end
class Inner
  def permit! = :another_result
end
params=[{}, {title:"t",other:nil}, {title: {id:2},other:[{id:3}]}, {title:Inner.new}]
[Fields,ActionController::Parameters].each do |klass|
  params.each do |values|
    [[:permit!],[:slice!],[:slice!,:title],[:select!],[:reject!],[:reverse_merge!,{title:"fallback"}],[:compact!],[:[]=,:foo,{a:1}]].each do |name,*args|
      p0=klass.new(values)
      actual=p0.public_send(name,*args)
      expected=case name
      when :compact! then values.value?(nil) ? p0 : nil
      when :[]= then args.last
      else p0
      end
      raise name.to_s unless expected.equal?(actual)
    end
  end
end
p [ActionPack.version.to_s,64]
