# frozen_string_literal: true

# Audited's sweeper invokes controller#current_user, which can trigger Warden
# failure handling on 401 responses. Task Pilot passes audit context explicitly,
# so the sweeper is not needed.
module Audited
  class Sweeper
    def around(controller)
      yield
    end
  end
end
