import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["submit", "error", "password", "passwordToggle"]

  async submit(event) {
    event.preventDefault()
    this.errorTarget.hidden = true
    this.errorTarget.textContent = ""
    this.submitTarget.disabled = true

    const form = this.element
    const token = document.querySelector('meta[name="csrf-token"]')?.content

    try {
      const response = await fetch(form.action, {
        method: "POST",
        credentials: "same-origin",
        headers: {
          "Accept": "application/json",
          "Content-Type": "application/json",
          "X-CSRF-Token": token || ""
        },
        body: JSON.stringify({
          email: form.elements.email.value,
          password: form.elements.password.value,
          remember_me: Boolean(form.elements.remember_me?.checked),
          website: form.elements.website?.value || "",
          form_started_at: form.elements.form_started_at?.value
        })
      })

      if (response.ok) {
        const redirectTarget = this.safeRedirectPath(
          this.element.dataset.redirectTo ||
            new URLSearchParams(window.location.search).get("redirect_to") ||
            new URLSearchParams(window.location.search).get("return_to") ||
            new URLSearchParams(window.location.search).get("next")
        )
        window.location.assign(redirectTarget || "/dashboard")
        return
      }

      const payload = await response.json().catch(() => ({}))
      this.showError(payload.error?.message || "Sign in could not be completed. Try again.")
    } catch (_error) {
      this.showError("Sign in could not be completed. Try again.")
    } finally {
      this.submitTarget.disabled = false
    }
  }

  safeRedirectPath(value) {
    if (typeof value !== "string" || value.trim() === "") return null
    try {
      const url = new URL(value, window.location.origin)
      if (url.origin !== window.location.origin) return null
      if (!url.pathname.startsWith("/")) return null
      if (url.pathname.startsWith("//")) return null
      return url.pathname + url.search + url.hash
    } catch (_error) {
      return null
    }
  }

  togglePassword() {
    const input = this.passwordTarget
    const button = this.passwordToggleTarget
    const show = input.type === "password"

    input.type = show ? "text" : "password"
    button.setAttribute("aria-label", show ? "Hide password" : "Show password")
    button.setAttribute("aria-pressed", String(show))

    const showIcon = button.querySelector(".authentication-password-icon--show")
    const hideIcon = button.querySelector(".authentication-password-icon--hide")
    if (showIcon && hideIcon) {
      if (show) {
        showIcon.setAttribute("hidden", "")
        hideIcon.removeAttribute("hidden")
      } else {
        showIcon.removeAttribute("hidden")
        hideIcon.setAttribute("hidden", "")
      }
    }
  }

  showError(message) {
    this.errorTarget.textContent = message
    this.errorTarget.hidden = false
  }
}
