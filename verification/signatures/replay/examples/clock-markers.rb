require "active_support"
require "active_support/core_ext"
expected={Date=>[:acts_like_date?],DateTime=>%i[acts_like_date? acts_like_time?],Time=>[:acts_like_time?],ActiveSupport::TimeWithZone=>[:acts_like_time?]}
tally=Hash.new(0)
%w[UTC Asia/Tokyo America/New_York].product([1900,1970,2000,2038,2100]).each do |z,y|
 Time.use_zone(z) do
  [Date.new(y),DateTime.new(y),Time.utc(y),Time.zone.local(y)].each do |x|
   expected.fetch(x.class).each do |m|
    raise unless x.method(m).owner==x.class && x.method(m).parameters.empty?
    raise unless x.public_send(m){ raise }.equal?(true)
    begin
     x.public_send(m,1)
     raise
    rescue ArgumentError
    end
    tally["#{x.class}##{m}"]+=1
   end
  end
 end
end
p tally
class AlternateDate < Date
 def acts_like_date? = :other
end
raise unless AlternateDate.today.acts_like_date? == :other
