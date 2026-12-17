import { useState } from "react";
import { User } from "../types";
import { api } from "../api";

type UserForm = Partial<User> & { confirmPassword?: string };

interface FormErrors {
    username?: string;
    password?: string;
    name?: string;
    company?: string;
    confirmPassword?: string;
    general?: string;
}

function AuthModel({
    onAuth,
}: {
    onAuth: (token: string, user: User) => void;
}) {
    const [activeRole, setActiveRole] = useState("applicant");
    const [mode, setMode] = useState("register");
    const [errors, setErrors] = useState<FormErrors>({});

    function validate(data: UserForm) {
        let e: FormErrors = {};

        if (!data.username) e.username = "Username is required";
        if (!data.password) e.password = "Password is required";

        if (mode === "register") {
            if (!data.name) e.name = "Name is required";

            if ((data.username?.length ?? 0) < 3)
                e.username = "Username must be at least 3 characters";
            if ((data.password?.length ?? 0) < 6)
                e.password = "Password must be at least 6 characters";
            if (data.password !== data.confirmPassword)
                e.confirmPassword = "Passwords don't match";
            if (activeRole === "recruiter" && !data.company)
                e.company = "Company is required for recruiters";
        }

        return e;
    }

    async function handleSubmit(e: React.FormEvent<HTMLFormElement>) {
        e.preventDefault();
        const formData = new FormData(e.currentTarget);
        const user_data = Object.fromEntries(
            formData.entries(),
        ) as UserForm;

        const validationErrors = validate(user_data);
        setErrors(validationErrors);

        if (Object.keys(validationErrors).length > 0) return;

        try {
            const fn = (mode === "login" ? api.auth.login : api.auth.register);
            const data = await fn({ ...user_data, role: activeRole });

            if (data.token) {
                const { token, user } = data;
                onAuth(token, user); // pass the user object to the parent component
            } else {
                setErrors({
                    general: data.message || "An error occurred. Please try again.",
                });
            }
        } catch (error) {
            const err = error as { status?: number; message?: string };
            if (err.message === "Failed to fetch" || !err.status)
                setErrors({ general: "Backend is not running" });
            else
                setErrors({ general: err.message || "An error occurred. Please try again." });
        }
    }

    return (
        <div className="auth-container">
            {mode === "register" ? (
                <h2 className="auth-title">Create a new Account</h2>
            ) : (
                <h2 className="auth-title">Welcome Back</h2>
            )}

            {mode === "register" && (
                <>
                    <p>You are:</p>
                    <button
                        className={activeRole === "recruiter" ? "active" : ""}
                        type="button"
                        onClick={() => setActiveRole("recruiter")}
                    >
                        Recruiter
                    </button>
                    <button
                        className={activeRole === "applicant" ? "active" : ""}
                        type="button"
                        onClick={() => setActiveRole("applicant")}
                    >
                        Applicant
                    </button>
                </>
            )}

            <form onSubmit={handleSubmit}>
                {mode === "register" && (
                    <>
                        <label htmlFor="name" className="sr-only">Name</label>
                        <input id="name" name="name" placeholder="Name" required />
                        {errors.name && (
                            <p className="field-error">{errors.name}</p>
                        )}
                    </>
                )}

                <label htmlFor="username" className="sr-only">Username</label>
                <input id="username" name="username" placeholder="Username" required />
                {errors.username && (
                    <p className="field-error">{errors.username}</p>
                )}

                <label htmlFor="password" className="sr-only">Password</label>
                <input
                    id="password"
                    name="password"
                    type="password"
                    placeholder="Password"
                    required
                />
                {errors.password && (
                    <p className="field-error">{errors.password}</p>
                )}

                {mode === "register" && (
                    <>
                        <label htmlFor="confirmPassword" className="sr-only">Confirm Password</label>
                        <input
                            id="confirmPassword"
                            name="confirmPassword"
                            type="password"
                            placeholder="Confirm Password"
                            required
                        />
                        {errors.confirmPassword && (
                            <p className="field-error">
                                {errors.confirmPassword}
                            </p>
                        )}
                    </>
                )}

                {mode === "register" && activeRole === "recruiter" && (
                    <>
                        <label htmlFor="company" className="sr-only">Company</label>
                        <input id="company" name="company" placeholder="Company" required />
                        {errors.company && (
                            <p className="field-error">{errors.company}</p>
                        )}
                    </>
                )}

                {errors.general && (
                    <p className="field-error">{errors.general}</p>
                )}

                <button type="submit">
                    {mode === "register" ? "Sign Up" : "Login"}
                </button>
            </form>
            <div>
                <button
                    className={mode === "register" ? "active" : "login active"}
                    type="button"
                    onClick={() => {
                        setMode(mode === "register" ? "login" : "register");
                        setErrors({});
                    }}
                >
                    {mode === "register"
                        ? "Already have an account? Log In"
                        : "Don't have an account? Sign Up"}
                </button>
            </div>
        </div>
    );
}

export default AuthModel;
