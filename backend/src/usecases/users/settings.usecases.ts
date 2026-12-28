import sharp from "sharp";
import { SettingsRepository } from "../../repositories/users/settings.repository.js";
import { PasswordRecoveryRepository } from "../../repositories/auth/password-recovery.repository.js";
import { recoveryDigest } from "../auth/password-recovery.usecase.js";
import { AppError } from "../../utils/errors.js";
import type { Feedback } from "../../validators/users/settings.validator.js";

export class SettingsUseCases {
  constructor(private readonly store = new SettingsRepository(),
    private readonly limits = new PasswordRecoveryRepository()) {}

  async submit(uid: string, data: Feedback) {
    await this.limits.limit(recoveryDigest("feedback:"+uid), 6, 3600, new Date());
    let screenshot: Buffer | null = null;
    if (data.screenshot !== undefined) {
      try {
        const bytes = Buffer.from(data.screenshot,"base64");
        if (bytes[0] !== 255 || bytes[1] !== 216) throw new Error();
        screenshot = await sharp(bytes,{limitInputPixels: 2000000, failOn:"warning"}).timeout({seconds:3})
          .rotate().resize({width:960,height:960,fit:"inside",withoutEnlargement:true}).jpeg({quality:75}).toBuffer();
        if (screenshot.length > 131072) throw new Error();
      } catch { throw new AppError(400,"Invalid screenshot"); }
    }
    return this.store.submit(uid,data,screenshot);
  }
}
