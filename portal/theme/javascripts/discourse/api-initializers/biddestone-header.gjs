import Component from "@glimmer/component";
import dIcon from "discourse/helpers/d-icon";
import { apiInitializer } from "discourse/lib/api";
import { i18n } from "discourse-i18n";

function getPublicSiteUrl() {
  return settings.public_site_url?.trim().replace(/\/+$/, "") || "";
}

function getPublicSiteLabel() {
  return settings.public_site_label?.trim() || "Public Site";
}

class PublicSiteHeaderLink extends Component {
  get url() {
    return getPublicSiteUrl();
  }

  get label() {
    return getPublicSiteLabel();
  }

  <template>
    {{#if this.url}}
      <li class="header-dropdown-toggle bw-public-link-item">
        <a
          href={{this.url}}
          class="bw-public-link"
          title={{i18n (themePrefix "header.public_site_title")}}
          aria-label={{i18n (themePrefix "header.public_site_title")}}
          rel="noopener"
        >
          <span class="bw-public-link__label">{{this.label}}</span>
          <span class="bw-public-link__icon" aria-hidden="true">
            {{dIcon "arrow-up-right-from-square"}}
          </span>
        </a>
      </li>
    {{/if}}
  </template>
}

class BiddestoneFooter extends Component {
  get url() {
    return getPublicSiteUrl();
  }

  get label() {
    return getPublicSiteLabel();
  }

  get shouldShow() {
    return Boolean(this.url) && this.args.outletArgs?.showFooter !== false;
  }

  get documentsUrl() {
    return `${this.url}/documents/`;
  }

  get contactUrl() {
    return `${this.url}/contact/`;
  }

  <template>
    {{#if this.shouldShow}}
      <footer class="bw-footer" role="contentinfo">
        <div class="bw-footer__inner">
          <div class="bw-footer__brand">
            <span class="bw-footer__name">Biddestone Woods</span>
            <span class="bw-footer__tagline">
              {{i18n (themePrefix "footer.tagline")}}
            </span>
          </div>

          <nav class="bw-footer__nav" aria-label={{i18n (themePrefix "footer.nav_label")}}>
            <a
              href={{this.url}}
              class="bw-footer__link bw-footer__link--primary"
              rel="noopener"
            >
              <span>{{this.label}}</span>
              <span class="bw-footer__icon" aria-hidden="true">
                {{dIcon "arrow-up-right-from-square"}}
              </span>
            </a>
            <a href={{this.documentsUrl}} class="bw-footer__link" rel="noopener">
              {{i18n (themePrefix "footer.documents_label")}}
            </a>
            <a href={{this.contactUrl}} class="bw-footer__link" rel="noopener">
              {{i18n (themePrefix "footer.contact_label")}}
            </a>
          </nav>
        </div>
      </footer>
    {{/if}}
  </template>
}

export default apiInitializer("1.14.0", (api) => {
  const url = getPublicSiteUrl();
  if (!url) {
    return;
  }

  const label = getPublicSiteLabel();

  // 1. Top Menu (Header bar)
  api.headerIcons.add("biddestone-public-site", PublicSiteHeaderLink, {
    before: "search",
  });

  // 2. Side Menu (Left sidebar & mobile hamburger menu)
  api.addCommunitySectionLink({
    name: "biddestone-public-site",
    href: url,
    title: i18n(themePrefix("header.public_site_title")),
    text: label,
    icon: "arrow-up-right-from-square",
  });

  // 3. Page Footer (below-footer outlet)
  api.renderInOutlet("below-footer", BiddestoneFooter);
});
