# A field edit preserves the parameter object. A nested write or another
# exit can give the method an entirely different value.
SHOP = {
  "write" => {
    "app/controllers/parcels_controller.rb" => <<~'RUBY'
      class ParcelsController < ActionController::Base
        def draft
          parcel = params.require(:order).permit(:note)
          parcel[:note] = "ready"
          parcel
        end

        def nested
          parcel = params.require(:order).permit(:note)
          parcel[:note] = (parcel = 1)
          parcel
        end

        def alternate
          parcel = params.require(:order).permit(:note)
          return false if parcel.empty?
          parcel
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["field update", nil, "Instance[%w[ActionController::Parameters Object Kernel BasicObject]]", "ParcelsController#draft"],
  ["rebinding inside an edit", nil, "1", "ParcelsController#nested"],
  ["another exit", nil, "false", "ParcelsController#alternate"]
].freeze
