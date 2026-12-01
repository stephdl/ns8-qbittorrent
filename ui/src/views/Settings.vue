<!--
  Copyright (C) 2026 Nethesis S.r.l.
  SPDX-License-Identifier: GPL-3.0-or-later
-->
<template>
  <cv-grid fullWidth>
    <cv-row>
      <cv-column class="page-title">
        <h2>{{ $t("settings.title") }}</h2>
      </cv-column>
    </cv-row>
    <cv-row v-if="error.getConfiguration">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.get-configuration')"
          :description="error.getConfiguration"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row v-if="isRouteMissing">
      <cv-column>
        <NsInlineNotification
          kind="warning"
          :title="$t('settings.no_route_title')"
          :description="$t('settings.no_route_description')"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row>
      <cv-column>
        <cv-tile light>
          <cv-form @submit.prevent="configureModule">
            <!-- web access -->
            <h4 class="mg-bottom-md">{{ $t("settings.web_access") }}</h4>
            <NsTextInput
              :label="$t('settings.qbittorrent_fqdn')"
              placeholder="torrent.example.org"
              v-model.trim="host"
              class="mg-bottom"
              :helper-text="$t('settings.qbittorrent_fqdn_helper')"
              :invalid-message="$t(error.host)"
              :disabled="stillLoading"
              ref="host"
            />
            <NsToggle
              value="letsEncrypt"
              :label="core.$t('apps_lets_encrypt.request_https_certificate')"
              v-model="isLetsEncryptEnabled"
              :disabled="stillLoading"
              class="mg-bottom"
            >
              <template #tooltip>
                <div class="mg-bottom-sm">
                  {{ core.$t("apps_lets_encrypt.lets_encrypt_tips") }}
                </div>
                <div class="mg-bottom-sm">
                  <cv-link @click="goToCertificates">
                    {{ core.$t("apps_lets_encrypt.go_to_tls_certificates") }}
                  </cv-link>
                </div>
              </template>
              <template slot="text-left">{{
                $t("settings.disabled")
              }}</template>
              <template slot="text-right">{{
                $t("settings.enabled")
              }}</template>
            </NsToggle>
            <NsInlineNotification
              v-if="isLetsEncryptCurrentlyEnabled && !isLetsEncryptEnabled"
              kind="warning"
              :title="
                core.$t('apps_lets_encrypt.lets_encrypt_disabled_warning')
              "
              :description="
                core.$t(
                  'apps_lets_encrypt.lets_encrypt_disabled_warning_description',
                  {
                    node: status.node_ui_name
                      ? status.node_ui_name
                      : status.node,
                  }
                )
              "
              :showCloseButton="false"
            />

            <!-- administrator -->
            <h4 class="mg-bottom-md mg-top">
              {{ $t("settings.admin_account") }}
            </h4>
            <NsInlineNotification
              kind="info"
              :title="$t('settings.admin_account_info_title')"
              :description="$t('settings.admin_account_info_description')"
              :showCloseButton="false"
            />
            <NsTextInput
              :label="$t('settings.admin_username')"
              placeholder="admin"
              v-model.trim="adminUsername"
              :helper-text="$t('settings.admin_username_helper')"
              :invalid-message="$t(error.admin_username)"
              :disabled="stillLoading"
              class="mg-bottom maxwidth"
              ref="admin_username"
            />
            <NsToggle
              v-if="isAdminPasswordSet"
              key="changeAdminPassword"
              value="changeAdminPassword"
              :label="$t('settings.change_admin_password')"
              v-model="isChangePassword"
              :disabled="stillLoading"
              class="mg-bottom"
            >
              <template slot="text-left">{{
                $t("settings.disabled")
              }}</template>
              <template slot="text-right">{{
                $t("settings.enabled")
              }}</template>
            </NsToggle>
            <NsPasswordInput
              v-if="isPasswordActive"
              key="adminPassword"
              v-model="adminPassword"
              :newPasswordLabel="$t('settings.admin_password')"
              :confirmPasswordLabel="$t('settings.admin_password_confirm')"
              :newPasswordInvalidMessage="$t(error.admin_password)"
              :confirmPasswordInvalidMessage="$t(error.admin_password_confirm)"
              :passwordHideLabel="core.$t('password.hide_password')"
              :passwordShowLabel="core.$t('password.show_password')"
              :lengthLabel="core.$t('password.long_enough')"
              :lowercaseLabel="core.$t('password.lowercase_letter')"
              :uppercaseLabel="core.$t('password.uppercase_letter')"
              :numberLabel="core.$t('password.number')"
              :symbolLabel="core.$t('password.symbol')"
              :equalLabel="core.$t('password.equal')"
              :focus="focusPasswordField"
              :minLength="12"
              :disabled="stillLoading"
              @passwordValidation="onAdminPasswordValidation"
              class="mg-bottom maxwidth"
            />

            <!-- torrent port -->
            <h4 class="mg-bottom-md mg-top">
              {{ $t("settings.network") }}
            </h4>
            <NsTextInput
              type="number"
              :label="$t('settings.torrent_port')"
              v-model.number="torrentPort"
              :helper-text="$t('settings.torrent_port_helper')"
              :invalid-message="$t(error.torrent_port)"
              :disabled="stillLoading"
              class="mg-bottom maxwidth"
              ref="torrent_port"
            />

            <!-- rsync over SSH -->
            <h4 class="mg-bottom-md mg-top">
              {{ $t("settings.rsync") }}
            </h4>
            <cv-text-area
              :label="$t('settings.ssh_authorized_keys')"
              v-model="sshAuthorizedKeys"
              :helper-text="$t('settings.ssh_authorized_keys_helper')"
              :invalid-message="$t(error.ssh_authorized_keys)"
              :disabled="stillLoading"
              :rows="4"
              class="mg-bottom maxwidth"
              ref="ssh_authorized_keys"
            />
            <NsInlineNotification
              v-if="sshPort && configuredHost"
              kind="info"
              :title="$t('settings.rsync_command_title', { port: sshPort })"
              :description="rsyncCommand"
              :showCloseButton="false"
            />

            <!-- notifications -->
            <h4 class="mg-bottom-md mg-top">
              {{ $t("settings.notifications") }}
            </h4>
            <NsInlineNotification
              v-if="!loading.getConfiguration && !isSmarthostEnabled"
              kind="warning"
              :title="$t('settings.smarthost_disabled_title')"
              :description="$t('settings.smarthost_disabled_description')"
              :actionLabel="$t('settings.go_to_smarthost')"
              @action="goToSmarthost"
              :showCloseButton="false"
            />
            <NsToggle
              value="mailNotify"
              :label="$t('settings.mail_notify')"
              v-model="isMailNotifyEnabled"
              :disabled="stillLoading"
              class="mg-bottom"
            >
              <template #tooltip>
                {{ $t("settings.mail_notify_tooltip") }}
              </template>
              <template slot="text-left">{{
                $t("settings.disabled")
              }}</template>
              <template slot="text-right">{{
                $t("settings.enabled")
              }}</template>
            </NsToggle>
            <template v-if="isMailNotifyEnabled">
              <NsTextInput
                :label="$t('settings.mail_to')"
                placeholder="admin@example.org"
                v-model.trim="mailTo"
                :invalid-message="$t(error.mail_to)"
                :disabled="stillLoading"
                class="mg-bottom maxwidth"
                ref="mail_to"
              />
              <NsTextInput
                :label="$t('settings.mail_from')"
                :placeholder="mailFromPlaceholder"
                v-model.trim="mailFrom"
                :helper-text="$t('settings.mail_from_helper')"
                :invalid-message="$t(error.mail_from)"
                :disabled="stillLoading"
                class="mg-bottom maxwidth"
                ref="mail_from"
              />
            </template>

            <!-- backup -->
            <h4 class="mg-bottom-md mg-top">
              {{ $t("settings.backup") }}
            </h4>
            <NsToggle
              value="backupDownloads"
              :label="$t('settings.backup_downloads')"
              v-model="isBackupDownloadsEnabled"
              :disabled="stillLoading"
              class="mg-bottom"
            >
              <template slot="text-left">{{
                $t("settings.disabled")
              }}</template>
              <template slot="text-right">{{
                $t("settings.enabled")
              }}</template>
            </NsToggle>
            <NsInlineNotification
              kind="info"
              :title="
                isBackupDownloadsEnabled
                  ? $t('settings.backup_downloads_on_title')
                  : $t('settings.backup_downloads_off_title')
              "
              :description="
                isBackupDownloadsEnabled
                  ? $t('settings.backup_downloads_on_description')
                  : $t('settings.backup_downloads_off_description')
              "
              :showCloseButton="false"
            />

            <NsInlineNotification
              v-if="error.configureModule"
              kind="error"
              :title="$t('action.configure-module')"
              :description="error.configureModule"
              :showCloseButton="false"
            />
            <NsInlineNotification
              v-if="error.getStatus"
              kind="error"
              :title="$t('action.get-status')"
              :description="error.getStatus"
              :showCloseButton="false"
            />
            <NsInlineNotification
              v-if="validationErrorDetails.length"
              kind="error"
              :title="core.$t('apps_lets_encrypt.cannot_obtain_certificate')"
              :showCloseButton="false"
            >
              <template #description>
                <div class="flex flex-col gap-2">
                  <div
                    v-for="(detail, index) in validationErrorDetails"
                    :key="index"
                  >
                    {{ detail }}
                  </div>
                </div>
              </template>
            </NsInlineNotification>
            <NsButton
              kind="primary"
              :icon="Save20"
              :loading="loading.configureModule"
              :disabled="stillLoading"
              >{{ $t("settings.save") }}</NsButton
            >
          </cv-form>
        </cv-tile>
      </cv-column>
    </cv-row>
  </cv-grid>
</template>

<script>
import to from "await-to-js";
import { mapState } from "vuex";
import {
  QueryParamService,
  UtilService,
  TaskService,
  IconService,
  PageTitleService,
} from "@nethserver/ns8-ui-lib";

export default {
  name: "Settings",
  mixins: [
    TaskService,
    IconService,
    UtilService,
    QueryParamService,
    PageTitleService,
  ],
  pageTitle() {
    return this.$t("settings.title") + " - " + this.appName;
  },
  data() {
    return {
      q: {
        page: "settings",
      },
      status: {},
      validationErrorDetails: [],
      urlCheckInterval: null,
      host: "",
      configuredHost: "",
      isLetsEncryptEnabled: false,
      isLetsEncryptCurrentlyEnabled: false,
      isRouteConfigured: true,
      adminUsername: "",
      configuredUsername: "",
      adminPassword: "",
      isAdminPasswordSet: false,
      isChangePassword: false,
      adminPasswordValidation: null,
      focusPasswordField: { element: "" },
      torrentPort: "",
      sshPort: 0,
      sshAuthorizedKeys: "",
      isSmarthostEnabled: false,
      isMailNotifyEnabled: false,
      mailTo: "",
      mailFrom: "",
      isBackupDownloadsEnabled: false,
      loading: {
        getConfiguration: false,
        configureModule: false,
        getStatus: false,
      },
      error: {
        getConfiguration: "",
        configureModule: "",
        getStatus: "",
        host: "",
        lets_encrypt: "",
        admin_username: "",
        admin_password: "",
        admin_password_confirm: "",
        torrent_port: "",
        ssh_authorized_keys: "",
        mail_to: "",
        mail_from: "",
      },
    };
  },
  computed: {
    ...mapState(["instanceName", "core", "appName"]),
    rsyncCommand() {
      return `rsync -av -e "ssh -p ${this.sshPort}" ${this.configuredUsername}@${this.configuredHost}:/ ./downloads/`;
    },
    stillLoading() {
      return (
        this.loading.getConfiguration ||
        this.loading.configureModule ||
        this.loading.getStatus
      );
    },
    isPasswordActive() {
      // before the configuration loads every instance looks unconfigured
      if (this.loading.getConfiguration) {
        return false;
      }
      return !this.isAdminPasswordSet || this.isChangePassword;
    },
    isRouteMissing() {
      // a first configuration has no route yet: only a saved host without route means a clone
      return (
        !this.loading.getConfiguration &&
        this.configuredHost &&
        !this.isRouteConfigured
      );
    },
    mailFromPlaceholder() {
      return "noreply@" + (this.host || "torrent.example.org");
    },
  },
  watch: {
    adminPassword() {
      this.error.admin_password = "";
      this.error.admin_password_confirm = "";
    },
    isChangePassword() {
      this.adminPassword = "";
      this.error.admin_password = "";
      this.error.admin_password_confirm = "";
    },
  },
  created() {
    this.getConfiguration();
    this.getStatus();
  },
  beforeRouteEnter(to, from, next) {
    next((vm) => {
      vm.watchQueryData(vm);
      vm.urlCheckInterval = vm.initUrlBindingForApp(vm, vm.q.page);
    });
  },
  beforeRouteLeave(to, from, next) {
    clearInterval(this.urlCheckInterval);
    next();
  },
  methods: {
    goToCertificates() {
      this.core.$router.push("/settings/tls-certificates");
    },
    goToSmarthost() {
      this.core.$router.push("/settings/smarthost");
    },
    onAdminPasswordValidation(validation) {
      this.adminPasswordValidation = validation;
    },
    async getStatus() {
      this.loading.getStatus = true;
      this.error.getStatus = "";
      const taskAction = "get-status";
      const eventId = this.getUuid();
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.getStatusAborted
      );
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.getStatusCompleted
      );
      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          extra: {
            title: this.$t("action." + taskAction),
            isNotificationHidden: true,
            eventId,
          },
        })
      );
      const err = res[0];
      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.getStatus = this.getErrorMessage(err);
        this.loading.getStatus = false;
        return;
      }
    },
    getStatusAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.getStatus = this.$t("error.generic_error");
      this.loading.getStatus = false;
    },
    getStatusCompleted(taskContext, taskResult) {
      this.status = taskResult.output;
      this.loading.getStatus = false;
    },
    async getConfiguration() {
      this.loading.getConfiguration = true;
      this.error.getConfiguration = "";
      const taskAction = "get-configuration";
      const eventId = this.getUuid();
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.getConfigurationAborted
      );
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.getConfigurationCompleted
      );
      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          extra: {
            title: this.$t("action." + taskAction),
            isNotificationHidden: true,
            eventId,
          },
        })
      );
      const err = res[0];
      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.getConfiguration = this.getErrorMessage(err);
        this.loading.getConfiguration = false;
        return;
      }
    },
    getConfigurationAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.getConfiguration = this.$t("error.generic_error");
      this.loading.getConfiguration = false;
    },
    getConfigurationCompleted(taskContext, taskResult) {
      const config = taskResult.output;
      this.host = config.host;
      this.configuredHost = config.host;
      this.isLetsEncryptEnabled = config.lets_encrypt;
      this.isLetsEncryptCurrentlyEnabled = config.lets_encrypt;
      this.isRouteConfigured = config.route_configured;
      // a new instance proposes admin, the admin can pick another name
      this.adminUsername = config.admin_username || "admin";
      this.configuredUsername = this.adminUsername;
      this.isAdminPasswordSet = config.admin_password_set;
      this.torrentPort = config.torrent_port;
      this.sshPort = config.ssh_port;
      this.sshAuthorizedKeys = config.ssh_authorized_keys;
      this.isSmarthostEnabled = config.smarthost_enabled;
      this.isMailNotifyEnabled = config.mail_notify;
      this.mailTo = config.mail_to;
      this.mailFrom = config.mail_from;
      this.isBackupDownloadsEnabled = config.backup_downloads;
      this.isChangePassword = false;
      this.adminPassword = "";
      this.loading.getConfiguration = false;
      this.focusElement("host");
    },
    validateConfigureModule() {
      this.clearErrors(this);
      this.validationErrorDetails = [];
      let isValidationOk = true;

      const fail = (field, message, focus = true) => {
        this.error[field] = message;
        if (isValidationOk && focus) {
          this.focusElement(field);
        }
        isValidationOk = false;
      };

      if (!this.host) {
        fail("host", "common.required");
      }
      if (!/^[a-zA-Z0-9][a-zA-Z0-9._-]{2,31}$/.test(this.adminUsername)) {
        fail("admin_username", "settings.admin_username_invalid");
      }
      if (this.isPasswordActive) {
        const v = this.adminPasswordValidation;
        const isStrong =
          v &&
          v.isLengthOk &&
          v.isLowercaseOk &&
          v.isUppercaseOk &&
          v.isNumberOk &&
          v.isSymbolOk;
        if (!isStrong) {
          fail("admin_password", "settings.admin_password_too_weak", false);
          this.focusPasswordField = { element: "newPassword" };
        } else if (!v.isEqualOk) {
          fail(
            "admin_password_confirm",
            "settings.admin_password_mismatch",
            false
          );
          this.focusPasswordField = { element: "confirmPassword" };
        }
      }
      const port = Number(this.torrentPort);
      if (!Number.isInteger(port) || port < 1024 || port > 65535) {
        fail("torrent_port", "settings.torrent_port_invalid");
      }
      if (this.isMailNotifyEnabled && !this.mailTo) {
        fail("mail_to", "common.required");
      }
      return isValidationOk;
    },
    configureModuleValidationFailed(validationErrors) {
      this.loading.configureModule = false;
      let focusAlreadySet = false;
      for (const validationError of validationErrors) {
        const param = validationError.parameter;
        if (validationError.details) {
          this.validationErrorDetails = validationError.details
            .split("\n")
            .filter((detail) => detail.trim() !== "");
        } else {
          this.error[param] = this.$t("settings." + validationError.error);
          if (!focusAlreadySet) {
            if (param === "admin_password") {
              this.focusPasswordField = { element: "newPassword" };
            } else {
              this.focusElement(param);
            }
            focusAlreadySet = true;
          }
        }
      }
    },
    async configureModule() {
      if (!this.validateConfigureModule()) {
        return;
      }

      this.loading.configureModule = true;
      const taskAction = "configure-module";
      const eventId = this.getUuid();
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.configureModuleAborted
      );
      this.core.$root.$once(
        `${taskAction}-validation-failed-${eventId}`,
        this.configureModuleValidationFailed
      );
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.configureModuleCompleted
      );

      const data = {
        host: this.host,
        lets_encrypt: this.isLetsEncryptEnabled,
        admin_username: this.adminUsername,
        torrent_port: Number(this.torrentPort),
        ssh_authorized_keys: this.sshAuthorizedKeys,
        mail_notify: this.isMailNotifyEnabled,
        mail_to: this.isMailNotifyEnabled ? this.mailTo : "",
        mail_from: this.isMailNotifyEnabled ? this.mailFrom : "",
        backup_downloads: this.isBackupDownloadsEnabled,
      };
      if (this.isPasswordActive) {
        data.admin_password = this.adminPassword;
      }

      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          data,
          extra: {
            title: this.$t("settings.instance_configuration", {
              instance: this.instanceName,
            }),
            description: this.$t("settings.configuring"),
            eventId,
          },
        })
      );
      const err = res[0];
      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.configureModule = this.getErrorMessage(err);
        this.loading.configureModule = false;
        return;
      }
    },
    configureModuleAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.configureModule = this.$t("error.generic_error");
      this.loading.configureModule = false;
    },
    configureModuleCompleted() {
      this.loading.configureModule = false;
      this.getConfiguration();
    },
  },
};
</script>

<style scoped lang="scss">
@import "../styles/carbon-utils";
.mg-bottom {
  margin-bottom: $spacing-06;
}

.mg-bottom-md {
  margin-bottom: $spacing-05;
}

.mg-top {
  margin-top: $spacing-07;
}

.maxwidth {
  max-width: 38rem;
}
</style>
