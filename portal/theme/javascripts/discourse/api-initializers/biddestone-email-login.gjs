import { action } from "@ember/object";
import { apiInitializer } from "discourse/lib/api";

// Default the Biddestone Woods login page to passwordless 6-digit email code
// login (<CodeLoginForm>) instead of the password form. Users who explicitly
// choose password login can still switch via usePassword().
export default apiInitializer("1.14.0", (api) => {
  api.modifyClass(
    "controller:login",
    (Superclass) =>
      class extends Superclass {
        get showCodeLoginForm() {
          return this.canUseCodeLogin && this.loginMode !== "password";
        }

        @action
        usePassword(email) {
          super.usePassword(email);
          this.loginMode = "password";
        }
      }
  );
});
