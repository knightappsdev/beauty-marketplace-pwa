module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    def connect
      self.current_user = find_verified_user
    end

    private

    def find_verified_user
      # Check for authentication through cookies/session
      if authenticated_user = User.find_by(id: cookies.encrypted[:user_id])
        authenticated_user
      elsif authenticated_admin = Administrator.find_by(id: cookies.encrypted[:admin_id])
        authenticated_admin
      else
        reject_unauthorized_connection
      end
    end
  end
end