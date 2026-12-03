import { getNotificationConfig } from "../../../config/notifications.js";
import { z } from "zod";
import type {
  ChannelSendInput,
  ChannelSendResult,
  NotificationChannelSender,
} from "./notification-channel.js";

const metaResponse = z.object({
  messages: z.array(z.object({ id: z.string().optional() })).optional(),
  error: z.object({ message: z.string().optional(), code: z.number().optional() }).optional(),
});
const specialEvent = z.object({
  title: z.string(), dateTime: z.string(), location: z.string(), calendarUrl: z.string(), appUrl: z.string(),
});

/**
 * Meta WhatsApp Cloud API delivery for identified recipients with recorded consent.
 */
export class WhatsAppChannel implements NotificationChannelSender {
  readonly channel = "whatsapp" as const;

  constructor(
    private readonly config = getNotificationConfig(),
    private readonly fetchImpl: typeof fetch = fetch,
  ) {}

  async send(input: ChannelSendInput): Promise<ChannelSendResult> {
    if (!input.recipientPhone || !input.recipientUserId) {
      return {
        provider: this.config.whatsapp.provider,
        status: "failed",
        error: "Missing authorized WhatsApp recipient",
        retryable: false,
      };
    }

    if (this.config.whatsapp.provider === "meta") {
      if (input.payload.whatsappOptIn !== true) {
        return { provider: "meta", status: "failed", retryable: false, error: "WhatsApp recipient opt-in is required" };
      }
      return this.sendViaMeta(input, input.recipientPhone);
    }

    return {
      provider: this.config.whatsapp.provider,
      status: "failed",
      retryable: false,
      error: "WhatsApp Business delivery is not configured",
    };
  }

  private async sendViaMeta(
    input: ChannelSendInput,
    phone: string,
  ): Promise<ChannelSendResult> {
    const { accessToken, phoneNumberId, apiVersion, templateName, templateLanguage } =
      this.config.whatsapp;

    if (!accessToken || !phoneNumberId) {
      return {
        provider: "meta",
        status: "failed",
        retryable: false,
        error:
          "WHATSAPP_ACCESS_TOKEN and WHATSAPP_PHONE_NUMBER_ID are required for meta provider",
      };
    }

    const to = phone.replace(/^\+/, "");
    const url = `https://graph.facebook.com/${apiVersion}/${phoneNumberId}/messages`;

    const event = specialEvent.safeParse(input.payload.specialEvent).data;
    const template = event
      ? this.config.whatsapp.specialEventTemplateName ?? "special_event_invite"
      : templateName;
    const values = event
      ? [event.title, event.dateTime, event.location, event.calendarUrl, event.appUrl]
      : [input.payload.inviterName || "A friend", input.payload.groupName || "a group", input.payload.deepLink];
    const body = {
      messaging_product: "whatsapp",
      to,
      type: "template",
      template: {
        name: template,
        language: { code: templateLanguage },
        components: [
          {
            type: "body",
            parameters: values.map((value) => ({
              type: "text",
              text: String(value).replace(/\s+/g, " ").trim(),
            })),
          },
        ],
      },
    };

    try {
      const response = await this.fetchImpl(url, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${accessToken}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify(body),
        signal: AbortSignal.timeout(15_000),
      });

      const json = metaResponse.safeParse(await response.json()).data;
      if (!response.ok) {
        return {
          provider: "meta",
          status: "failed",
          response: { httpStatus: response.status, ...(json?.error?.code && { providerErrorCode: json.error.code }) },
          retryable: response.status === 429 || response.status >= 500,
          error:
            json?.error?.message ??
            `WhatsApp Cloud API HTTP ${response.status}`,
        };
      }

      const messageId = json?.messages?.[0]?.id;
      if (!messageId) {
        return { provider: "meta", status: "failed", retryable: false,
          error: "WhatsApp did not confirm message acceptance" };
      }
      return {
        provider: "meta",
        providerMessageId: messageId,
        status: "sent",
        response: { accepted: true },
      };
    } catch (error) {
      return {
        provider: "meta",
        status: "failed",
        error: error instanceof Error ? error.message : "WhatsApp send failed",
      };
    }
  }
}
