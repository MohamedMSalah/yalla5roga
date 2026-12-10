import type { NextFunction, Request, Response } from "express";
import { ListNotificationsUseCase } from "../../usecases/notifications/list-notifications.usecase.js";
import { MarkAllNotificationsReadUseCase } from "../../usecases/notifications/mark-all-notifications-read.usecase.js";
import { MarkNotificationReadUseCase } from "../../usecases/notifications/mark-notification-read.usecase.js";
import { UnauthorizedError, ValidationError } from "../../utils/errors.js";
import { notificationTarget } from "../../services/notifications/notification-target.js";
import { emitDataChange } from "../../realtime/data-changes.js";
import { listNotificationsQuerySchema } from "../../validators/notifications/notification.validator.js";
import { notificationData, type Notification } from "../../types/notifications/notification.types.js";
import { NotificationStateUseCase } from "../../usecases/notifications/notification-state.usecase.js";

export class NotificationController {
  constructor(
    private readonly listNotifications = new ListNotificationsUseCase(),
    private readonly markRead = new MarkNotificationReadUseCase(),
    private readonly markAllRead = new MarkAllNotificationsReadUseCase(),
    private readonly state = new NotificationStateUseCase(),
  ) {}

  list = async (req: Request, res: Response, next: NextFunction) => {
    try {
      if (!req.user?.uid) throw new UnauthorizedError();

      const parsed = listNotificationsQuerySchema.safeParse(req.query);
      if (!parsed.success) {
        throw new ValidationError(
          parsed.error.issues
            .map((issue) => `${issue.path.join(".") || "request"}: ${issue.message}`,
            )
            .join("; "),
        );
      }
      const { limit, cursor } = parsed.data;
      const toResponse = (row: Notification) => {
        const target = notificationTarget(row.event_key, row.type);
        const data = notificationData(row.data);
        return { ...data, ...row,
          eventType: typeof data.notificationType === "string" ? data.notificationType : target.type,
          messageId: typeof data.messageId === "string" ? data.messageId : target.messageId,
        };
      };

      // The page and the unread/preferences summary are independent reads.
      // Run them concurrently so the inbox endpoint pays one Neon round trip.
      const [page, summary] = await Promise.all([
        this.listNotifications.executePage(req.user.uid, {
          limit: limit ?? 20,
          cursor,
        }),
        this.state.summary(req.user.uid),
      ]);
      res.json({
        success: true,
        data: page.items.map(toResponse),
        ...summary,
        next_cursor: page.nextCursor,
        pagination: { limit: limit ?? 20, nextCursor: page.nextCursor },
      });
    } catch (error) {
      next(error);
    }
  };

  preferences = async (req: Request, res: Response, next: NextFunction) => {
    try {
      if (!req.user?.uid) throw new UnauthorizedError();
      res.json({
        success: true,
        data: await this.state.preferences(req.user.uid),
      });
    } catch (error) {
      next(error);
    }
  };

  updatePreferences = async (
    req: Request,
    res: Response,
    next: NextFunction,
  ) => {
    try {
      if (!req.user?.uid) throw new UnauthorizedError();
      const data = await this.state.updatePreferences(req.user.uid, req.body);
      emitDataChange({ kind: "inbox" }, [req.user.uid]);
      res.json({ success: true, data });
    } catch (error) {
      next(error);
    }
  };

  systemPayload = async (req: Request, res: Response, next: NextFunction) => {
    try {
      if (!req.user?.uid) throw new UnauthorizedError();
      const data = await this.state.systemPayload(
        req.user.uid,
        req.params.id as string,
      );
      res.setHeader("Cache-Control", "no-store");
      res.json({ success: true, data });
    } catch (error) {
      next(error);
    }
  };

  markAsRead = async (req: Request, res: Response, next: NextFunction) => {
    try {
      if (!req.user?.uid) throw new UnauthorizedError();
      const notification = await this.markRead.execute(
        req.params.id as string,
        req.user.uid,
      );
      emitDataChange({ kind: "inbox" }, [req.user.uid]);
      res.json({ success: true, data: notification });
    } catch (error) {
      next(error);
    }
  };

  markAllAsRead = async (req: Request, res: Response, next: NextFunction) => {
    try {
      if (!req.user?.uid) throw new UnauthorizedError();
      const result = await this.markAllRead.execute(req.user.uid);
      emitDataChange({ kind: "inbox" }, [req.user.uid]);
      res.json({ success: true, data: result });
    } catch (error) {
      next(error);
    }
  };
}
