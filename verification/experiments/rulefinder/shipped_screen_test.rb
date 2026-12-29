# frozen_string_literal: true

require_relative "shipped_screen"

graph = ShippedScreen.new
graph.scan(<<~SHOP)
  class Shop
    def plain
      params.require(:x).permit(:name)
    end
    def nested
      params.require(:x).permit(items: [])
    end
    def skipped
      params.require(:x)&.permit(:name)
    end
  end
SHOP
raise unless graph.counts == { [true, false] => 1, [true, true] => 1 }

# Normal completion alone does not identify the receiver.
foreign = Object.new
def foreign.permit(*) = 42
raise unless foreign.permit(:name) == 42 && foreign.permit(items: []) == 42
