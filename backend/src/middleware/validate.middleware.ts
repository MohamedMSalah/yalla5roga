import type { NextFunction, Request, Response } from "express";
import type { ZodType } from "zod";
import { ValidationError } from "../utils/errors.js";

type RequestSchemas = {
  body?: ZodType;
  query?: ZodType;
  params?: ZodType;
};

export function validate(schemas: RequestSchemas) {
  return (req: Request, _res: Response, next: NextFunction) => {
    try {
      if (schemas.body) {
        req.body = schemas.body.parse(req.body);
      }

      if (schemas.query) {
        const parsed = schemas.query.parse(req.query);
        // Express 5 exposes query through a getter. Retain only validated fields.
        Object.defineProperty(req, "query", { configurable: true, enumerable: true, value: parsed });
      }

      if (schemas.params) {
        const parsed = schemas.params.parse(req.params);
        req.params = parsed as Request["params"];
      }

      next();
    } catch (error) {
      if (
        error &&
        typeof error === "object" &&
        "issues" in error &&
        Array.isArray((error as { issues: unknown[] }).issues)
      ) {
        const issues = (
          error as {
            issues: Array<{ path: (string | number)[]; message: string }>;
          }
        ).issues;

        const message = issues
          .map((issue) => {
            const path = issue.path.join(".") || "request";
            return `${path}: ${issue.message}`;
          })
          .join("; ");

        return next(new ValidationError(message));
      }

      next(error);
    }
  };
}
