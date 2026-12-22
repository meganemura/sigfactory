class EntryProbeController < ActionController::Base
  before_action :gate
  def gate
    head :no_content if request.env["probe.perform"]
    request.env["probe.return"]
  end
  def index
    request.env["probe.entered"]=true
    head :ok
  end
end
[true,false].repeated_permutation(2){|performed,value|
  env=Rack::MockRequest.env_for("/")
  env["probe.perform"]=performed
  env["probe.return"]=value
  result=EntryProbeController.action(:index).call(env)
  p [performed,value,result.first,env["probe.entered"]]
  raise unless result.first==(performed ? 204 : 200) && !!env["probe.entered"]==!performed
}
